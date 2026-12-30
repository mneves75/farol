# Farol laptop client

Use Python 3.9+ on the operator's Mac or Linux laptop. The [adapter](../client/farol.py) uses the standard library and opens no listener. Python is unnecessary on the server. Run the offline checks from the repository root with `python3 -B client/test_farol.py -v`. They start a fake local executable and inspect SSH arguments without opening a connection.

## Local rehearsal

Start the coordinator and worker as described in the [main guide](../README.md). Use the same `FAROL_HOME` and matching executable in the client terminal. The local option executes that trusted binary with the single argument `rpc`. Keep executable and connection choices under operator control.

```sh
printf '%s\n' '{"op":"capabilities"}' | python3 -B client/farol.py --local .build/release/farold rpc
python3 -B client/farol.py --local .build/release/farold observe --once
```

The one-shot `rpc` command reads one UTF-8 JSON object through EOF. It writes a single JSON reply. Exit 0 means RPC success, 1 means rejection or transport failure, 2 means invalid input. A successful submission acknowledges a request. Verify terminal status and artifact separately.

## Verify a native result independently

Take the epoch, digest, test names and optional engine fingerprint from your own submission and the operator approval. Example commands for a local rehearsal follow.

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

The adapter handles one JSON-RPC request per line, serially. Send `initialize` and `notifications/initialized` before `tools/list` or `tools/call`. Each call returns the RPC reply as JSON text, with `isError` on a failed exchange. Treat remote output and artifact bytes as untrusted data. The table gives the arguments for MCP. For one-shot RPC, add the corresponding `op` field.

| Tool | Arguments | Use |
|---|---|---|
| `capabilities` | none | Check current policy and capture the enrollment `epoch` |
| `doctor` | none | Request a fresh health check |
| `list` | none | Inspect visible jobs |
| `submit` | `epoch`, `id`, `recipe`, conditional `digest` | Omit digest for `canary`. Supply a 64-character lowercase hex digest for `swift.test`, `linux.offline` or `model.local` |
| `status` | `id` | Reconcile after disconnect or poll until terminal |
| `artifact` | `id` | Fetch available evidence |
| `cancel` | `epoch`, `id` | Request cancellation, then verify status |
| `stage` | `epoch`, `files` | Available only with explicit operator opt-in |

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

Run the observer on an independent, continuously powered laptop using a dedicated observer alias. Choose a new private log file. Keep the first and last samples at least 72 hours apart. Stop with Ctrl-C and run the second command.

```sh
(umask 077 && set -C && python3 -B client/farol.py --host farol-observer observe > observations.jsonl)
python3 -B client/soak.py < observations.jsonl
```

The summary requires at least 8,641 samples, strictly increasing timestamps, no gap over 45 seconds, one enrollment, current canary evidence and recent export status. Exit 0 means a clean observation window, 1 means incomplete coverage or a condition to investigate, and 2 means malformed evidence. Planned maintenance can make a window unclean. Preserve it and account for those minutes in [drill C13](../DRILLS.md). An export timestamp alone cannot establish off-host durability. Separately compare receipts, verify restore and record the impact of the planned restart.
