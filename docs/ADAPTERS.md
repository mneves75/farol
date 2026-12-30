# Optional worker recipes

Both recipes ship disabled. They run only through the system worker and share the single heavy slot. A rehearsal cannot exercise them. The desktop guide is separate and has no job endpoint.

## Qualification and enrollment

Choose the profile **before signing and provisioning**. In the staged release the authority may set `services.linuxGuest`, `services.localModel` or both to `qualified`, preserving every other byte of `examples/desired-state.json`. Follow the [release and installation procedure](DEPLOY.md). Changing the installed profile in place is rejected as drift. Leave the system drained while qualifying the separate assets below.

1. Use a dedicated, non-admin worker without credentials, signing identities, registry logins or access to personal data. Protect the worker's trust domain from other workloads. Enforce outbound denial for the worker **and** any VM, image and registry services it uses. Test it independently with a controlled endpoint. A CLI flag cannot constrain a separate daemon.
2. In authorized maintenance, provision reviewed, licensed, offline assets under `/Library/Farol/Adapters/`. Use fixed, root-owned regular files with no symlinks, hard links, set-ID bits, writable ACLs or group/other write permission. Use root-owned, non-writable ancestor directories. Grant the worker read access and execution of the tool. Qualify all linked libraries, launch services and runtime components together. The worker checks Unix modes and hashes the named files. It cannot audit ACLs or transitive dependencies.
3. Complete the applicable [drills](../DRILLS.md) on the exact build from the service identity. Keep a small, non-secret record at `/Library/Farol/Adapters/<recipe>.qualification` (1–65,536 bytes) with date, UID, build, dependency versions and digests, limits, tested cases, results and operator. A missing test or any failure keeps the recipe disabled. The software checks the record's digest. The operator attests to its contents.
4. With the queue drained and services stopped, install a root-owned `/private/var/db/farol/adapters.json` readable by the worker, at most 16 KiB. Include only qualified recipes. Use decimal UID and build strings from the target, ISO 8601 UTC expiry within 30 days, and full lowercase SHA-256 hex. Replace all placeholders. This example deliberately fails validation.

```json
{
  "linux.offline": {
    "workerUID": "<worker uid>", "osBuild": "<build>", "expires": "<UTC timestamp>",
    "qualified": "logout-reboot-offline-cleanup",
    "toolSHA256": "<container>", "assetSHA256": "<kernel>",
    "imageSHA256": "<guest OCI digest>", "initSHA256": "<init OCI digest>",
    "evidenceSHA256": "<linux.offline.qualification>"
  },
  "model.local": {
    "workerUID": "<worker uid>", "osBuild": "<build>", "expires": "<UTC timestamp>",
    "qualified": "offline-pressure-cancel",
    "toolSHA256": "<llama-completion>", "assetSHA256": "<model.gguf>",
    "evidenceSHA256": "<model.local.qualification>"
  }
}
```

5. Confirm that the signed release already selected the matching recipe. Restart through the operator's service procedure, check capabilities and approve the exact bundle, recipe, ordered checks and policy fingerprint. A changed fingerprint requires a new approval. Revoke by draining, stopping services and withdrawing the recipe from `adapters.json`. Repeat qualification after any relevant change. A different profile requires a separately signed deployment.

`ready` indicates valid local qualification, file metadata and evidence. Execution rechecks the policy fingerprint, hashes the executable and asset under the deadline, and checks the fingerprint again before accepting output. A live guest API, healthy model and sufficient capacity require a real canary. Use the policy fingerprint in the returned toolchain field to find the exact archived configuration. The operator must preserve each approved configuration with its evidence.

Each attempt has a private directory and explicit environment, closed input, discarded stderr, a 64 KiB stdout limit, at most four requested threads or vCPUs and the smaller of the job deadline or 600 seconds. Artifacts are inert, untrusted bytes. The worker never installs software, starts a provider service or retries a failed guest on the host.

## linux.offline

Use a qualified Apple silicon host with macOS 26 or newer. Stage `container` and `kernel` in the assets directory. Prepare a Linux ARM64 image offline with `/usr/bin/python3`, the Python standard library and [the fixed reporter](../examples/optional/farol-tests.py) at `/farol-tests.py`. Keep the image free of credentials, declared volumes, embedded private data and startup agents. Pin the image and init image in the worker's local Apple container store as `localhost/farol/guest@sha256:<digest>` and `localhost/farol/init@sha256:<digest>`. Use no registry listener. Confirm both exact references work with `container image inspect` and the worker's isolated HOME. The inspected CLI has no pull-never flag. Local inspection, loopback-only names and operator-enforced egress denial must all hold.

Prove headless API availability before login after unlock, after logout and after reboot. Verify `--network none` and `--no-dns` on the installed version with a controlled negative probe. Confirm no guest access to a synthetic home marker, agent socket, credentials or other jobs. Check removal after cancellation, interrupted startup and timeout. If the API needs a GUI login, or an offline control cannot be proved, leave the service disabled.

The guest has a read-only root, 1 GiB RAM, no Linux capabilities, UID/GID 65534 and one read-only bind of the attempt's input directory at `/input`. Stage up to 64 flat Python modules totaling at most 4 MiB. Use ASCII identifiers beginning with a letter and ending in `.py`. Only `test*.py` files are discovered. The [sample](../examples/optional/GuestJob/test_canary.py) expects `test_canary.Canary.test_sum`. Approve the sorted unique unittest IDs. The reporter rejects skipped, failed and empty suites. Stdout must exactly match one `PASS <id>` line per ID. Malicious guest code can fabricate stdout. Independently check any consequential result.

The worker records a random guest name in `work/.guest-pending` before starting. It allows ten extra seconds to delete that exact guest, even after cancellation. If deletion cannot be confirmed, keep the worker stopped. Inspect the named guest and mounted workspace as an operator, reconcile the job and verify the guest is absent before clearing the marker. Never run a global prune.

## model.local

Stage the reviewed `llama-completion` executable and one self-contained `model.gguf` no larger than 4 GiB. Check the pinned tool's exact CLI behavior, including offline startup with an empty cache, missing or corrupt model, cancellation, memory pressure and denial of concurrent work. Verify unrelated users cannot read the prompt, artifact or worker socket responses. Disable the recipe if any dependency can use a remote provider.

Stage only a [prompt.txt](../examples/optional/ModelJob/prompt.txt) containing 1–1,024 bytes of nonblank UTF-8 without NUL. Use the single check `completion.nonempty`. The prompt goes through a file. The process runs offline with no prompt echo, conversation, provider endpoint or model selector from the caller. It requests CPU inference, context 2,048 and up to 128 new tokens. These parameters do not impose an OS memory ceiling. Success requires a zero exit and nonblank UTF-8 output. Qualify with a known-answer prompt and review the actual output. The automated check measures liveness only.

## Open Skydive, attended guidance only

Keep `services.desktop` disabled. This local command has no job, RPC or system-service route. It requires a foreground terminal under a non-root operator in a dedicated graphical login. Before use, independently verify the approved publisher, Developer ID Team ID, bundle identifier, distribution and offline settings. The operator provisions a root-owned regular file at `/private/var/db/farol/desktop.json`, readable by the dedicated user, no writable ACLs or group/other write access, at most 2 KiB. Replace these invalid placeholders with the approved strings.

```json
{"operatorUID":"<decimal uid>","teamID":"<ten uppercase letters or digits>","bundleID":"<approved bundle identifier>"}
```

Run the following in order. The second invocation is a fresh request for human guidance. The [local helper](../examples/optional/desktop-guide) accepts the same arguments after `desktop`.

```sh
/usr/local/libexec/farol/farold desktop status
/usr/local/libexec/farol/farold desktop guidance --attended
```

The status check requires a local graphical [security session](https://developer.apple.com/documentation/security/sessiongetinfo%28_%3A_%3A_%3A%29), the operator's completed [console login](https://developer.apple.com/documentation/coregraphics/cgsessioncopycurrentdictionary%28%29) and an awake main display. It checks the [Developer ID signature](https://developer.apple.com/documentation/security/secstaticcodecheckvalidity%28_%3A_%3A_%3A%29) of `/Applications/Open Skydive.app` against the pinned team and identifier, including nested code and all architectures. [Offline validation](https://developer.apple.com/documentation/security/seccsflags/nonetworkaccess) omits online revocation and notarization checks. `runningAtPath` reports a matching app instance at that location, without attesting to its live state.

A failed check returns a nonzero exit. Exit zero confirms only the checks above. The public session fields used here cannot establish an unlocked screen, so `lockState` stays `unknown` and `automationAvailable` stays false. Farol cannot launch or activate the app, inject input, capture the screen, grant permissions or download software. It leaves the [private bridge](https://github.com/Valen-Team/open-skydive/blob/main/docs/getting-started.md) untouched, including its discovery credentials.

Manually verify the approved app, account, foreground window and offline settings. Use a synthetic document, no voice, no hosted verifier, no capture retention and no TCP proxy. If the local bridge is present, keep it private to this account. Choose guidance only. The operator performs each action and checks focus every time. Stop immediately on lock, focus loss, display loss, session change, denial, permission prompt, timeout or cancellation. Demonstrate the stop procedure before using the session.
