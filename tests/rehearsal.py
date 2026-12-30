"""Local integration test. Uses disposable state and synthetic inputs only."""
import base64
import contextlib
import hashlib
import json
import os
from pathlib import Path
import secrets
import sqlite3
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
BIN = ROOT / ".build/release/farold"
PROFILE = ROOT / "examples/desired-state.json"


def check(value, detail):
    if not value:
        raise AssertionError(detail)


def run(home, *args, stdin=None, expect=True):
    result = subprocess.run([BIN, *args], input=stdin, capture_output=True, timeout=135,
                            env={**os.environ, "FAROL_HOME": str(home)})
    try:
        data = json.loads(result.stdout)
    except ValueError as exc:
        raise AssertionError((args, result.returncode, result.stderr[-600:])) from exc
    check(result.returncode == (0 if expect else 1) and data["ok"] is expect, (args, data))
    return data


@contextlib.contextmanager
def home():
    path = ROOT / ("." + secrets.token_hex(3))
    check(len(os.fsencode(path / "run/control.sock")) < 104, "use a shorter checkout path")
    path.mkdir(mode=0o700)
    try:
        yield path
    finally:
        subprocess.run(["/usr/bin/trash", str(path)], check=True)


def provision(path):
    plan = run(path, "configure", PROFILE)
    check(plan["changes"], "first install should change state")
    run(path, "apply", PROFILE, "stale", expect=False)
    run(path, "apply", PROFILE, plan["planHash"])
    again = run(path, "configure", PROFILE)
    check(not again["changes"], "reapply must be empty")
    run(path, "apply", PROFILE, again["planHash"])


@contextlib.contextmanager
def coordinator(path):
    service = subprocess.Popen([BIN, "serve"], env={**os.environ, "FAROL_HOME":str(path)},
                               stdout=subprocess.PIPE)
    try:
        for _ in range(100):
            if service.poll() is not None:
                raise AssertionError(service.stdout.read())
            if (path / "run/control.sock").exists():
                try:
                    yield_health = run(path, "doctor")
                    break
                except AssertionError:
                    pass
            time.sleep(0.1)
        else:
            raise TimeoutError("coordinator unavailable")
        yield yield_health["epoch"]
    finally:
        if service.poll() is None:
            service.terminate()
        service.wait(timeout=10)
        service.stdout.close()


def main():
    check(os.geteuid() != 0, "do not run as root")
    with home() as original, home() as fresh:
        provision(original)
        provision(fresh)
        print("PASS configuration approval and no-op reapply", flush=True)
        key = secrets.token_bytes(32)
        archive = original / "copy.farol"
        with coordinator(original) as epoch:
            run(original,"serve",expect=False)
            check(not run(original,"doctor")["healthy"], "cannot be healthy without worker")
            for verb in ["approve","qualify","pull","stop","finish"]:
                run(original,"rpc",stdin=json.dumps({"op":verb}).encode(),expect=False)
            submitted = run(original,"submit",epoch,"build-a","canary")
            check(submitted["state"]=="queued",submitted)
            run(original,"submit",epoch,"build-a","swift.test","a"*64,expect=False)
            run(original,"submit",epoch,"build-b","canary")
            check(run(original,"cancel",epoch,"build-b")["state"]=="cancelled","queued cancel")
        with coordinator(original) as recovered:
            check(recovered==epoch,"normal restart lost epoch")
            check(run(original,"submit",epoch,"build-a","canary")["attempt"]==0,"lost job")
            result = run(original,"worker","--once")
            check(result.get("state")=="succeeded", (result,run(original,"status","build-a")))
            work = original / "work"
            before = set(work.iterdir())
            for _ in range(2):
                check(run(original, "worker", "--once").get("idle"), "unexpected idle claim")
                check(set(work.iterdir()) - before <= {work / "worker.lock"}, "idle probe leaked files")
            item = run(original,"artifact","build-a")
            receipt = item["receipt"]
            artifact = base64.b64decode(item["artifact"],validate=True)
            check(receipt["testCount"]==12 and len(artifact.splitlines())==12,receipt)
            check(receipt["artifactSHA256"]==hashlib.sha256(artifact).hexdigest(),receipt)
            replay = run(original,"submit",epoch,"build-a","canary")
            check(replay["receipt"]==receipt,"replay changed result")
            print("PASS disconnect, coordinator restart, replay, canary and artifact",receipt["testCount"],flush=True)
            staged = run(original,"stage",epoch,ROOT / "examples/SwiftJob")
            digest = staged["digest"]
            run(original,"submit",epoch,"example","swift.test",digest,expect=False)
            inspection = run(original,"inspect",digest)
            check(base64.b64decode(inspection["files"]["main.swift"]) == (ROOT/"examples/SwiftJob/main.swift").read_bytes(),"wrong source")
            run(original,"approve",epoch,digest,"swift.test","sum,reverse")
            run(original,"submit",epoch,"example","swift.test",digest)
            result = run(original,"worker","--once")
            check(result.get("state")=="succeeded",(result,run(original,"status","example")))
            check(run(original,"artifact","example")["receipt"]["passed"]==["sum","reverse"],"wrong tests")
            client = [sys.executable,"-B",str(ROOT/"client/farol.py"),"--local",str(BIN)]
            env = {**os.environ,"FAROL_HOME":str(original)}
            verify = client + ["verify","example","--origin","rehearsal","--epoch",epoch,"--digest",digest,"--tests"]
            for expected, code in [("sum,reverse",0),("sum",1)]:
                proof = subprocess.run(verify+[expected],env=env,capture_output=True,timeout=15)
                check(proof.returncode==code and json.loads(proof.stdout)["verified"] is (code==0),proof)
            response = subprocess.run(client+["rpc"],input=b'{"op":"status","id":"example"}\n',env=env,capture_output=True,timeout=15)
            check(response.returncode==0 and json.loads(response.stdout)["state"]=="succeeded",response)
            observer = subprocess.run(client+["observe","--once"],env=env,capture_output=True,timeout=15)
            check(observer.returncode==0,observer)
            print("PASS approved Swift bundle, laptop transport and live observer",flush=True)
            run(original,"submit",epoch,"interrupted","canary")
            run(original,"drain")
            run(original,"submit",epoch,"busy","canary",expect=False)
            backup = run(original,"backup",archive,stdin=key)
            check(run(original,"doctor")["backup"]=="exported_not_restore_verified","missing backup status")
            check(hashlib.sha256(archive.read_bytes()).hexdigest()==backup["archiveSHA256"],backup)
            run(original,"backup",archive,stdin=key,expect=False)
        run(fresh,"restore",archive,stdin=secrets.token_bytes(32),expect=False)
        check(not (fresh/"state/jobs.sqlite").exists(),"bad key created database")
        run(fresh,"restore",archive,stdin=key)
        run(fresh,"restore",archive,stdin=key,expect=False)
        with coordinator(fresh) as rotated:
            check(rotated!=epoch,"restore kept epoch")
            check(run(fresh,"doctor")["drained"],"restore is not drained")
            check(run(fresh,"doctor")["backup"]=="no_export_recorded","restored an export claim")
            historical = run(fresh,"artifact","build-a")
            check(historical["imported"] is True and historical["receipt"]==receipt,"lost provenance")
            check(receipt["mode"]=="rehearsal" and receipt["epoch"]==epoch,"wrong origin")
            check(run(fresh,"inspect",digest)["recipe"] is None,"approval survived")
            check(run(fresh,"status","interrupted")["state"]=="held","old job resumed")
            run(fresh,"resume",rotated,expect=False)
            run(fresh,"resolve",rotated,"interrupted","abandon-after-cleanup")
            run(fresh,"qualify",rotated)
            run(fresh,"resume",rotated)
            run(fresh,"submit",rotated,"build-a","canary",expect=False)
            run(fresh,"submit",epoch,"stale","canary",expect=False)
            run(fresh,"submit",rotated,"fresh","canary")
            check(run(fresh,"worker","--once").get("state")=="succeeded","fresh job did not run")
            print("PASS encrypted snapshot, wrong-key refusal, re-enrollment and new canary",flush=True)
        # Simulate a lost executor without leaving an orphan or injecting an executable.
        with sqlite3.connect(fresh / "state/jobs.sqlite") as db:
            db.execute("UPDATE jobs SET state='running',token='fixture' WHERE id='fresh'")
        with coordinator(fresh):
            check(run(fresh,"status","fresh")["state"]=="held","orphan not quarantined")
            check(run(fresh,"worker","--once")["idle"],"orphan did not fence new work")
        print("PASS interrupted worker quarantined",flush=True)


if __name__=="__main__":
    main()
