# Farol verification record

## Unreleased client

`python3 -B client/test_farol.py -v` passed all ten tests on Python 3.9.6 and 3.15.3. The [observation reader measurements](../progress.md#observation-reader-after-110) cover synthetic data on the operator's laptop. Earlier test counts below refer to their respective versions.

## 1.1.0 candidate

On 30 December 2026, [macOS and Linux CI](https://github.com/mneves75/farol/actions/runs/52688403539) passed at `3cbfd77`. All 20 Swift and nine Python tests ran. The service rehearsal covered idle probes, the approved non-canary path, encrypted restore, wrong-key refusal and quarantine. The website passed 12 browser combinations. The [measurements](../progress.md) separate local observations from CI. These results do not qualify system mode.

## Guided agent workflow

[CI at 4c528ab](https://github.com/mneves75/farol/actions/runs/52793651047) ran 17 planner checks, 14 Python tests, 20 Swift tests and 12 site cases. The foreground rehearsal used separate disposable homes. A new MCP session followed the original ID to verified success. The client refused a duplicate start and incomplete Swift expectations. After encrypted restore it distinguished an imported canary from fresh work and refused the wrong history. The demo printed a verified verdict and all twelve named lines.

The local offline installer and Python 3.9.6 and 3.15.3 checks passed. The local full suite timed out waiting for a build slot before compilation. Both model checkers found 61 distinct states and no violation in the bounded [guide model](../models/README.md#guided-first-job). Six synthetic log windows tested the 45-second boundary and four failure states. These fixtures do not satisfy the physical [qualification worksheet](../DRILLS.md).

## 1.0.0 baseline

29 December 2026 · Apple silicon MacBook Pro · macOS 27.4 build 26D5036l · Apple Swift 6.4.4

**Local rehearsal passed. System qualification remains open.** The local inventory correctly classified this development machine as an unlisted model and an unqualified OS build. No launch daemon was installed and no Mac mini was contacted to provision or test Farol.

## Reproduce

From the checkout root, run `./tests/verify.zsh`. The command finished with exit status 0. It uses disposable homes, a throwaway recovery key and a standard user account. Run it on a host with at least 22 GiB available, Swift 6, Python 3.9+ and a short checkout path.

| Check | Observed result |
|---|---|
| `tests/plan.zsh` | 17 passed, including malformed inventory, FileVault unknown and the actual local hardware |
| `deployment/test.zsh` | Offline preview and launchd definitions, plan approval, drift, interrupted install and conditional undo passed |
| `python3 -B client/test_farol.py -v` | 9 passed, covering MCP, staging, SSH arguments, observation, receipt checks and synthetic soak data |
| `swift build -c release -j 4` | Successful arm64 executable, installer preview printed the expected fixed destinations |
| `swift test -j 4` | 19 XCTest cases, zero failures across adapters, coordinator, database, native execution and Unix transport |
| `python3 -B tests/rehearsal.py` | All five integration checkpoints passed on real local services |
| `./farol demo` | One attempt, 12 checks passed, artifact returned. The recorded job duration was 740 ms on this host. This single observation is unsuitable for sizing a mini |

### Selected verification output

```text
PASS configuration approval and no-op reapply
PASS disconnect, coordinator restart, replay, canary and artifact 12
PASS approved Swift bundle, laptop transport and live observer
PASS encrypted snapshot, wrong-key refusal, re-enrollment and new canary
PASS interrupted worker quarantined
```

The standalone client rejected the same successful two-test artifact when told to expect only one test. A zero exit with missing checks also failed inside the native runner. After recovery the test confirmed the imported receipt still matched the original, the old ID could not be submitted again and old approvals had been cleared. Quarantine was exercised by simulating a lost worker in the disposable SQLite database.

The build's ad hoc signature passed `codesign --verify --strict`. No Developer ID signature, notarization or detached release signature was issued. The packaged executable is for local rehearsal only.

| SHA-256 | Value |
|---|---|
| arm64 executable | `417d9b59dcd37764032ff7d658ac94a776ef06c958d4790eee52237704b3aa95` |
| Canary artifact | `6ee7a4d40d03f75da67bc850604a755b5e2f5b358fe932b6ba7f5afd34e500a6` |

## Decisions after Council and review

Two independent Council responses recommended proceeding with changes. One Unix account represents one principal, even if several SSH keys exist. The implementation binds approvals to content, recipe, checks and engine. An expired lease holds the only slot until an operator reconciles it. Restores disarm approvals and rotate enrollment.

A separate focused review rejected system readiness. It flagged cross-mode provenance, removal with pending work and storage exhaustion. The implementation now persists operating mode, marks imported results, refuses historical request IDs, checks all work counts before stopping services and offers explicit result expiration. The offline tests cover these changes. An unreachable coordinator still blocks automated undo. The [operator recovery path](DEPLOY.md) requires independent confirmation of the service state.

## Remaining evidence

Use the [qualification worksheet](../DRILLS.md) on a dedicated Mac mini. The exact OS and power path, FileVault recovery, separate accounts, signed install and removal, management network, logged-out launchd execution, off-host recovery and 72-hour soak remain unverified. The [optional integrations](ADAPTERS.md) have contract checks only. No model, Linux image, desktop automation, file sharing or content caching was enabled.
