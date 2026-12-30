"""CLI acceptance tests. Record every transport operation, even a submit with no reply."""
import base64
import contextlib
import hashlib
import io
import json
import sys
import unittest
from unittest.mock import patch

import farol

EPOCH = "789ABD21-5B6E-4BA1-BE32-F09984734C19"
PIN = ["proof-7", "--epoch", EPOCH, "--origin", "system"]
READY = dict(ok=True, mode="system", epoch=EPOCH, healthy=True, qualified=True, held=0,
             drained=False, active=0, queued=0, reasons=[], capacity={"maxQueue": 8},
             recipes={"canary": {"available": True, "reasons": []}},
             backup="exported_not_restore_verified")
MISSING = dict(ok=False, error="unknown_job")
LOST = dict(ok=False, outcome="unknown", error="transport_failed")
QUEUED = dict(ok=True, state="queued", imported=False, id="proof-7", recipe="canary", digest="")


def canary(job_id, epoch, imported):
    names = "sum product sort reverse unique search slice filter parse unicode utf8 overflow".split()
    data = "".join("PASS " + name + "\n" for name in names).encode()
    receipt = dict(id=job_id, epoch=epoch, mode="system", recipe="canary", digest="",
                   testCount=12, passed=names, artifactSHA256=hashlib.sha256(data).hexdigest())
    return dict(QUEUED, id=job_id, imported=imported, state="succeeded", receipt=receipt,
                artifact=base64.b64encode(data).decode())


class GuideTests(unittest.TestCase):
    def invoke(self, args, *replies, code=1):
        output = io.StringIO()
        with patch.object(sys, "argv", ["farol.py", "--host", "synthetic", *args]), \
                patch.object(farol, "call", side_effect=replies) as transport, \
                contextlib.redirect_stdout(output):
            self.assertEqual(farol.main(), code, output.getvalue())
        requests = [entry.args[1] for entry in transport.call_args_list]
        return json.loads(output.getvalue()), requests

    def test_lost_submit_only_reads_original_id(self):
        for status in [QUEUED, MISSING, LOST, dict(QUEUED, state="held")]:
            result, calls = self.invoke(["first", *PIN], READY, MISSING, LOST, status,
                                        code=3 if status == QUEUED else 1)
            self.assertFalse(result["verified"])
            self.assertEqual(result["id"], PIN[0])
            lookup = dict(op="status", id=PIN[0])
            self.assertEqual(calls, [dict(op="capabilities"), lookup,
                                     dict(op="submit", id=PIN[0], epoch=EPOCH, recipe="canary"), lookup])
            self.assertEqual(result["next"], "follow" if status == QUEUED else "reconcile")
            if status in (MISSING, LOST):
                self.assertEqual(result["outcome"], "unknown")
        for status in [MISSING, dict(QUEUED, imported=True), dict(QUEUED, id="other")]:
            result, calls = self.invoke(["follow", *PIN], READY, status)
            self.assertEqual(result["next"], "reconcile")
            self.assertEqual(calls, [dict(op="capabilities"), lookup])

    def test_closed_admission_cannot_submit(self):
        for snapshot, reason in [
            (LOST, "signal_lost"), (dict(READY, held=1), "reconciliation_required"),
            (dict(READY, active=1), "busy"), (dict(READY, queued=8), "queue_full"),
            (dict(READY, recipes=None), "invalid_health"), (dict(READY, held=False), "invalid_health"),
            (dict(READY, drained=True), "drained"), (dict(READY, mode="rehearsal"), "unconfirmed_enrollment"),
            (dict(READY, epoch="0"+EPOCH[1:]), "unconfirmed_enrollment")]:
            result, calls = self.invoke(["first", *PIN], snapshot)
            self.assertEqual(result["actions"][0]["reason"], reason)
            self.assertEqual(calls, [dict(op="capabilities")])
        needs_proof = dict(READY, healthy=False, reasons=["canary_required"])
        result, calls = self.invoke(["first", *PIN], needs_proof, QUEUED)
        self.assertEqual(result["error"], "id_in_use")
        self.assertEqual(calls[-1], dict(op="status", id=PIN[0]))

    def test_diagnosis_separates_capacity_proof_and_restore(self):
        for health, access, capacity in [
            (READY, "reachable", "available"),
            (dict(READY, held=1), "reachable", "blocked"),
            (dict(READY, drained=True), "reachable", "blocked"),
            (dict(READY, healthy=False, reasons=["disk_reserve"]), "reachable", "blocked"),
            (dict(READY, reasons={}), "invalid", "unknown"),
            (LOST, "lost", "unknown")]:
            result, calls = self.invoke(["diagnose"], health)
            self.assertEqual(calls, [dict(op="doctor")])
            self.assertEqual((result["access"], result["capacity"]), (access, capacity))
            self.assertEqual(result["work"], "unverified")
            self.assertEqual(result["restore"], "unproven")
            self.assertTrue(all(item["action"] for item in result["actions"]))

    def test_restore_requires_two_proofs_and_final_capacity(self):
        old_epoch = "0" + EPOCH[1:]
        args = ["diagnose", *PIN, "--prior-id", "before", "--prior-epoch", old_epoch]
        old = canary("before", old_epoch, True)
        new = canary(PIN[0], EPOCH, False)
        for final, capacity in [(READY, "available"), (dict(READY, held=1), "blocked"),
                                (dict(READY, drained=True), "blocked")]:
            result, _ = self.invoke(args, READY, old, new, final, code=int(capacity != "available"))
            self.assertEqual(result["restore"], "demonstrated")
            self.assertEqual(result["capacity"], capacity)
        for invalid in [dict(old, imported=False), dict(old, artifact=""), LOST]:
            result, _ = self.invoke(args, READY, invalid, new, READY)
            self.assertEqual(result["restore"], "unproven")
        result, _ = self.invoke(args, READY, old, new, dict(READY, epoch=old_epoch))
        self.assertEqual(result["work"], "unverified")
        self.assertEqual(result["restore"], "unproven")


if __name__ == "__main__":
    unittest.main()
