# Operating Farol

## What the server trusts

A rehearsal is a local, same-user exercise. It demonstrates storage, scheduling and the protocol. **Any process with your UID can administer it.** Only use synthetic data and source you have reviewed. Use a short private path, at most 86 UTF-8 bytes for `FAROL_HOME`, because macOS limits the Unix socket address. The lab will never launch the system-only optional recipes.

For a dedicated machine, follow [deployment](DEPLOY.md). The installed coordinator and executor are distinct launchd jobs. The client and observer have separate identities. Administrative calls go from the owner through the installed CLI to the private socket. The coordinator checks the peer UID. One UID represents one principal regardless of SSH key. All jobs and artifacts in this installation share one trust domain. Do not use this as a multi-tenant service.

The [laptop adapter](CLIENT.md) cannot approve inputs, change service policy or act as a worker. User-owned files must stay outside service account reach. Native test programs still have the worker account's full permissions. Review every source file before approving. The test output is evidence of the declared contract, not proof that arbitrary code behaved honestly.

## Start and check

For local operation use the same working directory and `FAROL_HOME` in every terminal. The first shell runs `./farol serve`, the second runs `./farol worker`. Stop them with Ctrl-C after draining and checking active work. A worker in `--once` mode polls once and can return idle. An idle poll does not complete a queued job.

Use `./farol doctor` and `./farol capabilities` from the third terminal. On the installed server substitute the installed executable with `--system` under the appropriate identity. Read `healthy` and `reasons` even when `ok` is true. The latter means only that the request was handled. A fresh worker must compile and run the built-in canary before other recipes run. Idle workers request another canary after 30 minutes. One-hour-old evidence is stale. Worker contact expires after 15 seconds. The worker checks its selected compiler, OS build and binary against the current approval fingerprint.

The system profile starts drained. Validate the exact build and private access on the target. A production node requires the patch candidate from the inventory list, Apple silicon, a listed mini model, confirmed FileVault and the memory/disk baseline. The initial `qualify` is a manual attestation for a controlled pilot. Complete the real [drills](../DRILLS.md) before opening it to daily jobs. Future patches require review of the build list and a new release.

1. As the operator, read the current epoch from the installed `--system doctor`. Investigate every blocker. Do not bypass a failed host probe.
2. Under owner authorization invoke `--system qualify EPOCH`, then `--system resume EPOCH` as administrator. An unrecognized build remains blocked. The worker now runs the built-in check. Verify the receipt and a denied operation.
3. Confirm `healthy=true`, a recent canary and availability of the exact recipe. On the observer device, check the status through its restricted account. A machine at FileVault preboot cannot report application health.

## Submit and retrieve the sample

This example assumes a running **local rehearsal** and a healthy worker. Perform the review yourself in an owner-controlled checkout. The sample has two named tests. The command to approve is intentionally separate from staging.

```sh
epoch=$(./farol capabilities | /usr/bin/plutil -extract epoch raw -)
bundle=$(./farol stage "$epoch" examples/SwiftJob | /usr/bin/plutil -extract digest raw -)
./farol inspect "$bundle"
cat examples/SwiftJob/main.swift
/usr/bin/shasum -a 256 examples/SwiftJob/main.swift
```

Compare the displayed SHA-256 with the hash of the only file returned by inspection. If another client staged the bundle, inspect the exact bytes in the response using an inert viewer. Never execute a returned artifact.

```sh
./farol approve "$epoch" "$bundle" swift.test sum,reverse
./farol submit "$epoch" morning-42 swift.test "$bundle"
./farol status morning-42
```

Only after `state=succeeded` fetch `./farol artifact morning-42`. Compare the base64-decoded bytes with the receipt's SHA-256 and expected output in [the native contract](NATIVE.md). Retain the receipt outside the mini. Reuse the same epoch and ID on reconnect. A changed recipe or digest under an existing ID is a conflict. Always resolve a stale epoch with the operator before resubmission.

## Maintenance and incidents

| Signal | Action |
|---|---|
| New work needs to stop | `drain` prevents dispatch and admission. Running work continues. Check `active` and `held` before touching a worker |
| Emergency stop | `stop` drains, cancels queued work and requests cancellation of the active process group. Keep monitoring until `active=0` and there is no unresolved worker |
| Withdraw input approval | `revoke EPOCH DIGEST` invalidates approval and requests cancellation of matching work |
| One client wants to cancel | `cancel EPOCH ID` marks running work for cooperative termination. Verify the final state |
| Worker or coordinator lost | Reconcile the held ID, process tree, evidence, work directory and any guest marker. A missing heartbeat alone is insufficient to retry |
| Cleanup confirmed | `resolve EPOCH ID abandon-after-cleanup` retires the ID. `retry-after-cleanup` permits a bounded second attempt for eligible pure Swift jobs. A full waiting queue returns `queue_full` and leaves the original held. Inspect `list`, then cancel one queued job only if its owner agrees, or abandon the held job after reconciliation. Held work blocks claims, so waiting alone may not free a slot. Restored jobs cannot be retried this way |
| Missing or corrupt evidence | Do not accept the result. Preserve the database and compare with an external receipt. Investigate before submitting a new ID |
| Configuration drift | Stop admission and review the original profile and receipts. Never copy another node's database over live state |
| Storage pressure | Admission requires a free-space floor plus a 2 GiB working allowance. The operator may run `prune EPOCH` to remove unapproved, unattached uploads older than one day. Back up before retention changes |

The queue retains job identifiers, digests and terminal dispositions to prevent replay. After verifying an external backup and obtaining approval for removal, the operator can explicitly run `expire-results EPOCH`. This irreversibly clears receipts, artifacts and test metadata from terminal jobs finished more than 30 days ago. Their state becomes `expired` and the previous disposition is recorded in `reason`. Replay returns the expired entry. To release old inputs, revoke their approval, then run `prune EPOCH`. A bundle referenced by any unexpired job stays pinned. SQLite can reuse the freed pages. This action does not guarantee secure erasure or reduce the file length. There is no automatic deletion of completed work or remote replication.

The [client diagnosis](CLIENT.md#diagnose-without-changing-the-machine) separates access, capacity, independent job verification and restore evidence. Run it on the recovered instance with two saved canary IDs and their distinct epochs.

The health response distinguishes `no_export_recorded`, `exported_not_restore_verified` and `overdue` (24 hours since the last export). It also includes free GiB and the oldest queued age when available. The [observer and soak summary](CLIENT.md) can track these from a second device.

## Encrypted export and disaster recovery

The archive is a consistent SQLite snapshot sealed with AES-GCM. It contains jobs, receipts, artifacts, input bytes and approvals. Restoration requires an identical operating mode and profile. Historical results have `imported=true` and retain the original epoch and mode in the receipt. You can verify an old artifact, but cannot submit its ID again. Preserve the exact profile, release files, external receipt history and operator records separately. Keep the recovery key in an owner-controlled external vault, independent of the mini. Never send the key to a model, pass it as an argument, commit it, or store it alongside the archive.

The coordinator account runs `backup NEW_ARCHIVE` with exactly 32 uniformly random raw bytes via standard input from an approved key provider. It refuses to overwrite an archive. Validate the returned archive hash after copying to encrypted off-host storage. In a live system arrange this through a separately provisioned operator backup schedule. A successful backup requires a restore drill. A 24-hour target is a goal until the schedule and last verified restore are observed.

1. Keep the source node drained and fenced from dispatch. Prepare a new instance with the exact profile and empty state. For the system deployment use an isolated, stopped instance with the coordinator and worker offline. Preserve any original data and ensure the destination database does not exist.
2. Run `restore ARCHIVE` as the coordinator account, supplying the same raw key over stdin. The restore verifies the encrypted snapshot and database, clears bundle approvals, quarantines unfinished jobs, rotates the enrollment epoch and starts drained. No overwrite of an existing database is supported.
3. Start only the coordinator. Compare a known artifact with an independent receipt. Reconcile all outstanding requests with the source and the laptop, especially jobs that arrived after the backup. Retire old held jobs only once the source can no longer act.
4. Requalify, start the intended worker, resume explicitly and check a new canary. Verify the old epoch is rejected. Reapprove each required native bundle against the new worker.

The [integration test](../tests/rehearsal.py) exercises this sequence with a synthetic in-memory test key. No actual key provider, backup destination or service identity is touched.
