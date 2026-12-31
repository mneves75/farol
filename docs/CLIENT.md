# Farol laptop client

Use Python 3.9+ on the operator's Mac or Linux laptop. The [adapter](../client/farol.py) uses the standard library and opens no listener. Python is unnecessary on the server. Run the offline checks from the repository root with `python3 -B -m unittest discover -s client -p 'test_*.py' -v`. They start a fake local executable and inspect SSH arguments without opening a connection.

## Local rehearsal

Start the coordinator and worker as described in the [main guide](../README.md). Use the same `FAROL_HOME` and matching executable in the client terminal. The local option executes that trusted binary with the single argument `rpc`. Keep executable and connection choices under operator control.

```sh
printf '%s\n' '{"op":"capabilities"}' | python3 -B client/farol.py --local .build/release/farold rpc
python3 -B client/farol.py --local .build/release/farold observe --once
```

The one-shot `rpc` command reads one UTF-8 JSON object through EOF. It writes a single JSON reply. Exit 0 means RPC success, 1 means rejection or transport failure, 2 means invalid input. A successful submission acknowledges a request. Verify terminal status and artifact separately.

## Guide one job from a fresh agent session

Start with the built-in canary. It runs twelve named checks and takes no uploaded input. Use the ordinary client role and keep the worker running in another terminal. A system installation requires operator qualification and admission first.

1. Read `capabilities`. Compare the mode with the intended target and check the recipe. Confirm the target independently. The epoch identifies an enrollment and cannot authenticate a machine.
2. **Before submitting**, save a unique random ID, expected origin and observed epoch in the calling workspace. Keep one writer per ID. The client never writes to an agent-selected file.
3. Call `first` once with those arguments. It checks the live enrollment, worker, queue and ID. Only an explicit `unknown_job` at this initial lookup permits submission. A missing canary proof alone is allowed because this job can supply it.
4. For `next=follow`, wait briefly and call `follow` with the same arguments. After a disconnect, use only `follow`, even across a new session. It reads status and verifies a completed artifact. It has no write path. Stop on `reconcile` and ask the operator to resolve the original ID. A missing ID after submission could mean a restored queue.
5. Accept only `verified=true`. Keep the origin, epoch, ID, digest (empty for a canary) and ordered test names with the verdict. A job can pass while the host still needs a restore drill.

For an isolated local rehearsal, save the printed values before running `first`. To recover in another terminal, use those saved values without generating new ones.

```sh
id=$(/usr/bin/uuidgen)
epoch=$(./farol capabilities | /usr/bin/plutil -extract epoch raw -)
printf 'id=%s origin=rehearsal epoch=%s\n' "$id" "$epoch"
python3 -B client/farol.py --local .build/release/farold first "$id" --origin rehearsal --epoch "$epoch"
python3 -B client/farol.py --local .build/release/farold follow "$id" --origin rehearsal --epoch "$epoch"
```

For `first` and `follow`, exit 3 means queued or running, 0 means verified, 1 means blocked or unverified, and 2 means bad arguments. Each invocation checks status once after admission or during follow-up. The initial ID lookup and submission are separate transactions.

## Diagnose without changing the machine

`diagnose` alone needs only observer access. It checks access and capacity and lists missing evidence. Use the ordinary client role for artifact checks. Supply a current canary to check work. On an isolated restored instance, also supply a known canary from before the backup.

```sh
python3 -B client/farol.py --host farol-observer diagnose
python3 -B client/farol.py --local .build/release/farold diagnose "$new_id" \
  --origin rehearsal --epoch "$new_epoch" --prior-id "$old_id" --prior-epoch "$old_epoch"
```

| Field | What it establishes |
|---|---|
| `access` | Whether a usable health reply arrived. Lost contact cannot identify an outage, an unlock screen or a broken route. |
| `capacity` | Whether this snapshot shows room to work. A busy worker, held work, drain and pressure each have a specific next action. |
| `work` | A supplied current canary passed independent verification. A heartbeat alone is insufficient. |
| `restore` | The target returned an imported canary matching the saved old enrollment and a different, verified canary in the new enrollment. |
| `backup` | The coordinator's export status. A recent export cannot substitute for either canary. |

Exit 0 requires all four checks and a recent export. An incomplete drill returns 1 with suggested actions, even when access is healthy. A new machine correctly shows `restore=unproven`. Perform the [isolated recovery drill](OPERATIONS.md#encrypted-export-and-disaster-recovery) separately. These results cannot establish a particular archive's off-host durability, power recovery or another machine's readiness.

## Verify a native result independently

For Swift, **save approved expectations before submission**. Keep the ID, origin, epoch, digest, ordered test names and optional engine fingerprint from the operator's review. Never reconstruct them from the returned job. The verifier compares bytes and SHA-256, then checks the live enrollment again. Example commands for a local rehearsal follow.

```sh
python3 -B client/farol.py --local .build/release/farold verify first-job \
  --origin rehearsal --epoch "$epoch"
python3 -B client/farol.py --local .build/release/farold verify morning-42 \
  --origin rehearsal --epoch "$epoch" --digest "$digest" --tests sum,reverse
```

For an installed server use the dedicated client alias and `--origin system`. Add `--engine` with the approved fingerprint to require the same engine. Exit 0 requires the exact artifact bytes, hash, job ID, recipe, source digest, epoch, mode and ordered test names. A historical result fails this check. Exit 1 means the result could not be verified. Check status and connectivity before considering another submission. This verifies consistency against the expected report. It cannot establish that a program is honest or that a compromised machine is trustworthy.

## Remote access

Use only a tested private management route. The operator must separately set up a dedicated SSH config alias for each role, verify and pin the server host key out of band, and restrict each identity on the server to the designated Farol forced command. Use a read-only observer identity for monitoring. Never use an administrator or interactive account. Review the local SSH configuration, including any includes and hooks. The adapter cannot attest server-side restrictions.

`--host` accepts a simple alias and invokes `/usr/bin/ssh` in batch mode with strict host-key checking, public-key authentication, no connection sharing, no forwarding, no PTY and no remote command argument. Only the JSON request travels over stdin. Unknown or changed host keys require operator investigation. The client cannot enroll a machine or approve a digest.

## Stdio MCP

Configure your MCP host to launch the following process on the laptop. Replace both the absolute path and the alias with reviewed values. For rehearsal replace the two SSH arguments with `--local` and the absolute executable path. Set `FAROL_HOME` in the launching environment for that rehearsal.

```json
{
  "mcpServers": {
    "farol": {
      "command": "python3",
      "args": ["-B", "/absolute/path/to/client/farol.py", "--host", "farol-agent", "mcp"]
    }
  }
}
```

The adapter handles one JSON-RPC request per line, serially. Send `initialize` and `notifications/initialized` before `tools/list` or `tools/call`. Each call returns the RPC reply as JSON text, with `isError` on a failed exchange. Treat remote output and artifact bytes as untrusted data. The table gives the arguments for MCP. Only remote operations accept the corresponding `op` in one-shot RPC. The four local tools compose existing requests and cannot be forwarded as server operations.

| Tool | Arguments | Use |
|---|---|---|
| `capabilities` | none | Check current policy and capture the enrollment `epoch` |
| `doctor` | none | Request a fresh health check |
| `first` (local) | `id`, `origin`, `epoch` | Start one canary. Save arguments before the call |
| `follow` (local) | Same as `first` | Query the original canary and verify terminal success |
| `verify` (local) | `id`, `origin`, `epoch`, optional `engine` | For Swift also supply `digest` and the approved `tests` array in order |
| `diagnose` (local) | None, or the `first` arguments with optional `priorId` and `priorEpoch` together | Explain access, capacity, work and restore evidence |
| `list` | none | Inspect visible jobs |
| `submit` | `epoch`, `id`, `recipe`, conditional `digest` | Omit digest for `canary`. Supply a 64-character lowercase hex digest for `swift.test`, `linux.offline` or `model.local` |
| `status` | `id` | Reconcile after disconnect or poll until terminal |
| `artifact` | `id` | Fetch available evidence |
| `cancel` | `epoch`, `id` | Request cancellation, then verify status |
| `stage` | `epoch`, `files` | Available only with explicit operator opt-in |

For example, save these arguments before submitting an approved Swift digest. Use the same object for MCP `verify` after completion. Replace the illustrative values with the ones you recorded. CLI `--tests sum,reverse` expresses the same ordered list.

```json
{"id":"swift-42","origin":"rehearsal","epoch":"789ABD21-5B6E-4BA1-BE32-F09984734C19","digest":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","tests":["sum","reverse"]}
```

Choose a unique job ID of 1–64 ASCII letters, digits, dots, underscores or hyphens, starting with a letter or digit. Use the exact uppercase UUID returned by `capabilities` for each write. For example, replace the illustrative epoch below before submitting.

```json
{"op":"submit","epoch":"789ABD21-5B6E-4BA1-BE32-F09984734C19","id":"check-41","recipe":"canary"}
```

The client never retries a write or substitutes a newer epoch. Each exchange has a 20-second deadline and a 10 MiB frame limit. If the reply is lost, the outcome is unknown. Check `status` with the original ID. Reconcile any changed enrollment or missing result with the operator before considering a replay. Never reissue an uncertain request under a new ID.

### Opt-in staging

Only pass `--allow-stage` before `rpc` or `mcp` when authorized to transfer the inline bytes. For individual approval use the one-shot command. The MCP flag grants permission throughout that session. Keep it off for untrusted sessions and exclude secrets and private data. The client accepts a map of flat names to canonical standard base64, with 1–64 files and 6 MiB total decoded. Names follow the job ID alphabet with a 96-character limit. Duplicate and case-colliding names are rejected. The client never resolves an agent-supplied path. This sample stages a short text fixture and grants no execution permission.

```json
{"op":"stage","epoch":"789ABD21-5B6E-4BA1-BE32-F09984734C19","files":{"sample.txt":"SGVsbG8K"}}
```

## Independent observer

On a separate management device, run `python3 -B client/farol.py --host farol-watch observe`. It requests only `doctor` every 30 seconds, prints UTC-stamped JSON lines to stdout and sends no alerts. Stop with Ctrl-C. Add `--once` for a single sample.

| State | Single-sample exit | Meaning |
|---|---|---|
| `healthy` | 0 | A complete, healthy response arrived and the service is not drained |
| `drained` | 1 | Admission is paused with no other reported blockers |
| `check_failed` | 1 | A complete response reports unhealthy. Inspect `reasons` and `drained` |
| `signal_lost` | 2 | No usable health response, including timeout, denial or malformed reply |
| `unreachable` | continuous only | Three or more consecutive missing samples in this process |

A complete response resets the miss counter, even when the check fails. The observer includes the reported canary age and held and queued job counts when available. A lost signal cannot identify a power outage, a FileVault prompt or a worker failure. Inspect the actual canary artifact for test evidence. Backup and desktop checks are separate.

## Measure a 72-hour pilot

Run the observer on an independent, continuously powered laptop using a dedicated observer alias. Choose a new private log file. Measure a separate clean window outside restart and power drills. Keep the first and last samples at least 72 hours apart. Stop with Ctrl-C and run the second command.

```sh
(umask 077 && set -C && python3 -B client/farol.py --host farol-observer observe > observations.jsonl)
python3 -B client/soak.py < observations.jsonl
```

The summary requires at least 8,641 samples, strictly increasing timestamps, no gap over 45 seconds, one enrollment, current canary evidence and recent export status. Exit 0 means a clean observation window, 1 means incomplete coverage or a condition to investigate, and 2 means malformed evidence. Planned maintenance can make a window unclean. Preserve it and account for those minutes in [drill C13](../DRILLS.md). An export timestamp alone cannot establish off-host durability. Separately compare receipts, verify restore and record the impact of the planned restart.
