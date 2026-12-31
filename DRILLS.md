# Farol qualification worksheet

**Planned tests, all unrun on the target.** Use disposable installs, synthetic fixtures and an owner-supervised maintenance window for disruptive tests. Back up first. Verify recovery access locally. Never interrupt power to an active production machine. On a single live mini, defer the power drill until a safe window or use spare hardware. A VM can rehearse installation and recovery logic. It cannot validate the physical mini's power or preboot networking.

## Evidence header

Record the date, model identifier, memory, OS version and build, toolchain, profile digest, deployment method, storage class, network path, power option, UPS behavior and signed helper version. Use a random node identifier instead of the serial number. Store sensitive evidence locally. Mark each case PASS, FAIL, BLOCKED or UNTESTED. Attach a redacted receipt or observation with elapsed time. Re-run affected cases after a configuration, app, network, hardware or OS change.

**Minimum fixture.** A pinned, dependency-free Swift package with twelve named deterministic tests, a tiny known-output file and a second revision that intentionally fails one assertion. Run without a signing identity, provider login, network access or unlocked user keychain. Compare test identities and outcomes, not only the process status. Pin framework, runner and output format before using the fixture to gate a job.

## What the operator can know

| Observation from outside | Interpret as | Next safe action |
|---|---|---|
| Missed heartbeats, no verified path | Unreachable, cause unknown | Check power, gateway, cabling and console. Do not reset in a loop |
| Authenticated observation of a FileVault prompt | Awaiting human unlock | Owner uses the tested local or private recovery route. Never send credentials to a bot |
| SSH works, worker canary absent | OS reachable, service unproven | Inspect service registration, identity, workspace access and storage |
| Canary fresh, GUI logged out | Headless ready for approved recipes only | Accept headless work. Keep desktop unavailable |
| App active but permission, window or focus uncertain | Assisted work blocked | Pause the action. Require a fresh consent and target check |
| Queue reports success, receipt or output missing | Unverified result | Quarantine the record, reconcile the attempt and withhold the artifact |

## Core gate

In stage A, confirm the private route from a designated operator device and the absence of Remote Login access from a designated non-management test device under owner supervision. Use the existing service check only. Repeat for enabled address families and after restart. Record whether isolation is provided by the network. Do not approve a test that merely rejects a login after the service is already reachable.

Stage B rehearses the host profile and fixture restore. Stage C covers C3 in the current enrollment. Stage D covers C3 after queue restoration, together with C11. Re-run the entire applicable gate on the exact patch going into service.

| ID | Exercise | Required observation |
|---|---|---|
| C1 | Fresh install, second apply, then modify an owned setting as the operator | First diff is explicit. Second diff empty. Undo detects conflicting change and preserves it |
| C2 | Interrupt the installer between write and receipt on an isolated test installation | Re-probe finds partial work. Recovery neither duplicates service accounts nor overwrites drift |
| C3 | Submit the known fixture privately, disconnect before acknowledgment, follow the same ID without resubmitting and separately test replay after receipt expiry | One logical job and one accepted result. Changed bundle gives conflict. Expired result stays expired. After restore, stale enrollment IDs cannot start jobs |
| C4 | Use a disallowed identity and an unreviewed plugin. Once staging exists, supply a partial bundle, colliding names and oversized input | None reaches a native worker. Reject commands, arbitrary paths or another caller's artifact ID. Valid staging yields a digest and no authorization |
| C5 | Leave all GUI users logged out. Restart and observe from another device before and after an authorized unlock | Record preboot reachability and post-unlock worker UID. A new canary succeeds without a GUI session. If the unlock flow logs in a user, test logout separately and record the distinction |
| C6 | On a spare idle mini, separately test restoration after simulated utility loss, clean UPS shutdown with output cycling, and shutdown with AC still present | Record what powered on, whether the gateway returned, whether unlock required local presence and when a real job passed. Never equate power with readiness |
| C7 | Stop the worker before publication, then interrupt the coordinator after artifact rename and before database commit | Stale worker cannot publish. Reconcile each attempt. One accepted manifest at most. A potentially irreversible operation stays held |
| C8 | Return exit 0 with zero tests, the wrong revision, one skipped test, a missing output or a stale file | Each fails independently. Correct fixture still passes. Redacted diagnostics identify the mismatch |
| C9 | Simulate insufficient space via the admission model, remove the test volume while idle and present a different volume under the same name | Reject before work. Never write through the missing mount point or delete unrelated data |
| C10 | Trigger an owned service crash loop, then use drain and cancel during work | Backoff stops the loop. Status and cancellation remain responsive. Capacity returns only after cleanup |
| C11 | Restore consistent encrypted backup and manifest in isolation. Compare a post-backup client request | Verify artifacts, invalidate prior leases, reconcile missing IDs, re-enroll and run a new canary. No work starts merely because the backup was restored |
| C12 | Change the OS build in a fixture, then rehearse an actual supported update on the test system | Unknown build reports health and holds sensitive jobs. Re-qualification covers unlock, tooling, access, storage and consent |
| C13 | Run 72 hours across idle, compilation, scheduled smoke tests and one maintenance restart | Record all queue stalls, thermal and pressure events, duplicate receipts, hourly success rate and recovery times. Unknown gaps count as gaps |
| C14 | Remove the pilot from the test install after drain and export | Owned jobs disappear. Independent services, modified settings, retained data and owner access survive |

**Timing sheet.** Record UTC and elapsed time at power return, network ready, verified unlock prompt, unlock complete, daemon ready, first valid canary, first new job complete and GUI available. Separate time spent waiting for a person from service startup. If a step is invisible, record unknown. If recovery requires an operator, advertise operator-assisted recovery even after ten successful tests.

## Separate clean window and performance comparison

Outside C5, C6, C11 and C13, gather [observer evidence](docs/CLIENT.md#measure-a-72-hour-pilot) for at least 72 hours. Require 8,641 or more healthy samples with gaps of 45 seconds or less. Keep failed windows and every interruption. A synthetic log only checks the classifier.

For a proposed faster client, pair runs on the same dedicated mini, client, release, network and approved inputs. Alternate the order of baseline and candidate. Separate cold and warm runs and small reads from 6 MiB transfers. Record end-to-end time from client launch through independent verification. Measure startup, encoding, SSH, queue wait, execution and verification separately where observable. Leave unmeasured stages unknown.

Report median, p95, peak resident memory, idle CPU and measured energy per workload. Investigate a replacement only for a stage accounting for at least 20% of total time. Require a repeatable 10% reduction in end-to-end p95 without higher peak memory. Compare exact bytes and rejection behavior for malformed JSON, size limits, deadlines and lost replies. Preserve SSH and CryptoKit.

## Optional profiles

- **Linux guest.** Verify an offline image boots through the actual logged-out service, has no access to a synthetic marker in the host home, cannot contact a controlled private test endpoint and cannot see a host agent socket. Check that a subsequent guest lacks the previous marker and stale outputs. Repeat after logout, cancellation and reboot. One failure disables the worker.
- **Interactive help.** Use a blank test app. Try guidance, deny capture, deny control, move focus, disconnect display, lock, switch users, revoke access, press Escape, log out and upgrade. Verify no action crosses the last confirmed target or resumes automatically. Exercise each action independently and test the successful path again.
- **Model service.** Test offline startup, a bounded request, bad input, model absence, concurrent build rejection, memory pressure and cancellation. Confirm the service is inaccessible to an unrelated local identity. Never send captured prompts outside the machine to rescue a failed local call.
- **Sharing and caching.** Test permitted and refused users against an isolated drop zone. Verify quota, backup boundaries and file provenance. Measure real shared content reuse before spending disk on the cache.

## Go or hold

Admit only profiles whose mandatory tests pass on the exact model, OS build and network. Missing evidence disables that capability. A failed optional test should leave unrelated verified capabilities intact. Stop the pilot if an agent can administer the host, an untrusted input reaches native execution, a restore silently replays work or a claimed result lacks verifiable evidence.
