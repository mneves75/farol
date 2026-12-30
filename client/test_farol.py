#!/usr/bin/env python3
"""Run with python3 -B client/test_farol.py. As an executable this doubles as a fake farold."""
from contextlib import redirect_stdout
from io import BytesIO, StringIO
import json
import os
from pathlib import Path
import subprocess
import sys
import unittest

import farol
import soak
from datetime import datetime, timedelta, timezone

HERE = Path(__file__).resolve()
EPOCH = "789ABD21-5B6E-4BA1-BE32-F09984734C19"
HEALTH = {"ok": True, "healthy": True, "active": 1, "drained": False, "reasons": []}


def fake():
    request = json.loads(sys.stdin.buffer.read())
    assert os.environ["FAROL_HOME"] == "synthetic"
    mode = os.environ["FAKE_MODE"]
    if mode == "lost":
        print("private diagnostics", file=sys.stderr)
        return 255
    if mode == "double":
        print(json.dumps(HEALTH))
    if mode == "partial":
        print('{"ok":true,"healthy":true}')
    elif request["op"] == "doctor":
        print(json.dumps(HEALTH if mode != "failed" else dict(HEALTH, healthy=False, reasons=["disk"])))
    elif request["op"] == "capabilities":
        print(json.dumps({"ok": True, "epoch": EPOCH}))
    elif request.get("epoch", EPOCH) != EPOCH:
        print('{"ok":false,"error":"stale_epoch"}')
        return 1
    else:
        print(json.dumps({"ok": True, "echo": request}))
    return 0


def cli(*args, data="", mode="", code=0):
    proc = subprocess.run([sys.executable, "-B", str(HERE.with_name("farol.py")),
                           "--local", str(HERE), *args], text=True, capture_output=True, timeout=8,
                          input=data, env=dict(os.environ, FAROL_HOME="synthetic", FAKE_MODE=mode,
                                               PYTHONDONTWRITEBYTECODE="1"))
    if proc.returncode != code or proc.stderr:
        raise AssertionError((proc.returncode, proc.stderr, proc.stdout[:500]))
    return [json.loads(line) for line in proc.stdout.splitlines()]


def message(method, rid=None, **params):
    msg = {"jsonrpc": "2.0", "method": method, "params": params}
    if rid is not None:
        msg["id"] = rid
    return json.dumps(msg) + "\n"


INIT = message("initialize", 0, protocolVersion="2025-06-18") + message("notifications/initialized")


class ClientTests(unittest.TestCase):
    def test_mcp_wire_and_epoch(self):
        submit = {"epoch": EPOCH, "id": "job-1", "recipe": "canary"}
        frames = [message("tools/list", -1), INIT, message("tools/list", 1),
                  message("tools/call", 2, name="capabilities"),
                  message("tools/call", 3, name="submit", arguments=submit),
                  message("tools/call", 4, name="cancel", arguments={"epoch": "0"+EPOCH[1:], "id": "job-1"}),
                  message("tools/call", name="submit", arguments=submit),
                  message("ping", 5)]
        replies = cli("mcp", data="".join(frames))
        self.assertEqual([r["id"] for r in replies], [-1, 0, 1, 2, 3, 4, 5])
        self.assertEqual(replies[0]["error"]["code"], -32002)
        self.assertEqual(replies[1]["result"]["protocolVersion"], "2025-06-18")
        self.assertEqual({t["name"] for t in replies[2]["result"]["tools"]},
                         {"capabilities", "doctor", "status", "list", "submit", "artifact", "cancel"})
        payloads = [json.loads(r["result"]["content"][0]["text"]) for r in replies[3:6]]
        self.assertEqual(payloads[0]["epoch"], EPOCH)
        self.assertEqual(payloads[1]["echo"], dict(submit, op="submit"))
        self.assertTrue(replies[5]["result"]["isError"])
        self.assertEqual(payloads[2]["error"], "stale_epoch")

    def test_invalid_calls_never_dispatched(self):
        common = {"epoch": EPOCH, "id": "job"}
        invalid = [("cancel", {"id": "job"}), ("submit", {"id": "job", "recipe": "canary"}),
                   ("submit", dict(common, recipe="canary", digest="a"*64)),
                   ("submit", dict(common, recipe="swift.test")),
                   ("submit", dict(common, recipe="linux.offline", digest="../input")),
                   ("submit", dict(common, recipe="shell")), ("list", {"op": "drain"}),
                   ("stage", {"epoch": EPOCH, "files": {"source": "YQ=="}}),
                   ("admin", {}), ("status", {"id": ["job"]}), ("artifact", {"id": "../job"})]
        frames = [message("tools/call", i, name=name, arguments=args) for i, (name, args) in enumerate(invalid)]
        replies = cli("mcp", data=INIT + "".join(frames))
        self.assertEqual([r["error"]["code"] for r in replies[1:]], [-32602] * len(invalid))

    def test_recipes_and_reads(self):
        requests = [{"op": "submit", "id": "j", "epoch": EPOCH, "recipe": recipe, "digest": "f"*64}
                    for recipe in ["swift.test", "linux.offline", "model.local"]]
        requests.extend([{"op": "status", "id": "j"}, {"op": "artifact", "id": "j"}, {"op": "list"}])
        for request in requests:
            self.assertEqual(cli("rpc", data=json.dumps(request))[0]["echo"], request)

    def test_inline_stage(self):
        files = {"main.swift": "YQ==", "large": "YWJj" * 30000}
        request = {"op": "stage", "epoch": EPOCH, "files": files}
        self.assertEqual(cli("--allow-stage", "rpc", data=json.dumps(request))[0]["echo"], request)
        for invalid in [{"../a": "YQ=="}, {"a": "", "A": ""}, {"a": "bad!"}, {"a": "/path/to/data"},
                        {str(i): "" for i in range(65)}]:
            reply = cli("--allow-stage", "rpc", data=json.dumps(dict(request, files=invalid)), code=2)
            self.assertFalse(reply[0]["ok"])

    def test_malformed_frames(self):
        bad = ['{"id":1,"id":2}']
        bad.extend('{"params":{"nested":[' + n + ']}}' for n in
                   ("NaN", "Infinity", "-Infinity", "1e309", "-1e9999"))
        replies = cli("mcp", data="\n".join(bad) + "\n[]\n" + message("ping", 2))
        self.assertEqual([r["error"]["code"] for r in replies[:-1]], [-32700] * len(bad) + [-32600])
        self.assertEqual(replies[-1]["result"], {})
        self.assertFalse(cli("rpc", data='{"op":"list"}\n{"op":"list"}', code=2)[0]["ok"])

    def test_observer(self):
        for mode, code, state in [("", 0, "healthy"), ("failed", 1, "check_failed"),
                                  ("lost", 2, "signal_lost"), ("double", 2, "signal_lost"),
                                  ("partial", 2, "signal_lost")]:
            result, = cli("observe", "--once", mode=mode, code=code)
            self.assertEqual(result["state"], state)
            self.assertNotIn("private diagnostics", json.dumps(result))
        self.assertEqual(farol.observation({}, 2)["state"], "unreachable")
        drained = dict(HEALTH, drained=True, healthy=False, reasons=["drained"], canaryAgeSeconds=3)
        self.assertEqual(farol.observation(drained, 4)["state"], "drained")
        self.assertEqual(farol.observation(drained, 4)["canaryAgeSeconds"], 3)
        drained["reasons"].append("worker_offline")
        self.assertEqual(farol.observation(drained, 4)["state"], "check_failed")
        self.assertEqual(farol.observation(HEALTH, 4)["misses"], 0)

    def test_receipt_verification(self):
        import hashlib
        request = dict(id="sample", recipe="swift.test", digest="a"*64)
        receipt = dict(request, mode="system", epoch=EPOCH, passed=["x"], testCount=1,
                       artifactSHA256=hashlib.sha256(b"PASS x\n").hexdigest())
        job = dict(request, ok=True, state="succeeded", imported=False, receipt=receipt, artifact="UEFTUyB4Cg==")
        def verify(**overrides):
            return farol.verified_artifact({**job, **overrides}, "sample", "system", EPOCH, "a"*64, ["x"])
        self.assertTrue(verify())
        self.assertFalse(verify(imported=True))
        self.assertFalse(verify(artifact="YWJj"))
        self.assertFalse(verify(receipt=dict(receipt, mode="rehearsal")))
        self.assertFalse(verify(receipt=dict(receipt, passed=["another"])))

    def test_soak_needs_continuous_healthy_samples(self):
        start = datetime(2026, 1, 1, tzinfo=timezone.utc)
        health = farol.observation(dict(HEALTH, epoch=EPOCH, held=0, canaryAgeSeconds=30,
                                         backup="exported_not_restore_verified"), 0)
        data = [dict(health, observedAt=(start + timedelta(seconds=n*30)).isoformat()) for n in range(8641)]
        self.assertTrue(soak.summarize(data)["cleanWindow"])
        self.assertFalse(soak.summarize(data[::2])["continuousMonitoring"])
        data[2]["canaryAgeSeconds"] = 3600
        self.assertFalse(soak.summarize(data)["cleanWindow"])
        with self.assertRaises(ValueError):
            soak.summarize([data[1], data[0]])

    def test_soak_stream_boundaries(self):
        command = [sys.executable, "-B", str(HERE.with_name("soak.py"))]
        sample = b'{"observedAt":"2026-01-01T00:00:00+00:00","state":"drained"}'
        line = sample.ljust(16383) + b"\n"
        result = subprocess.run(command, input=line, capture_output=True, timeout=8)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stderr, b"")
        self.assertEqual(json.loads(result.stdout)["states"], {"drained": 1})

        next_sample = sample.replace(b"00:00:00", b"00:00:30")
        invalid = {"oversized": next_sample.ljust(16384) + b"\n", "partial": next_sample}
        for key, value in (("duplicate", b'{"a":1,"a":2}'), ("overflow", b"1e999"),
                           ("non-finite", b"NaN"), ("invalid UTF-8", b'"\xff"')):
            invalid[key] = next_sample[:-1] + b',"extra":' + value + b'}\n'
        for label, bad in invalid.items():
            with self.subTest(label=label), redirect_stdout(StringIO()) as output:
                self.assertEqual(soak.main(BytesIO(line + bad)), 2)
                self.assertEqual(json.loads(output.getvalue()),
                                 {"cleanWindow": False, "error": "invalid_observations"})

    def test_ssh_argv_only(self):
        for alias in ["-oBatchMode=no", "host command", "who@host", "host\n"]:
            with self.assertRaises(ValueError):
                farol.ssh_argv(alias)
        argv = farol.ssh_argv("private-mini")
        self.assertEqual(argv[-1], "private-mini")
        self.assertIn("-oStrictHostKeyChecking=yes", argv)
        self.assertIn("-oBatchMode=yes", argv)
        self.assertIn("-oClearAllForwardings=yes", argv)


if __name__ == "__main__":
    if sys.argv[1:] == ["rpc"]:
        sys.exit(fake())
    unittest.main()
