# Farol · A private Mac mini job server

[Site em português](https://mneves75.github.io/farol/) · [English site](https://mneves75.github.io/farol/en/) · [Video tutorial](https://mneves75.github.io/farol/en/#tutorial) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [MIT](LICENSE)

[![Checks](https://github.com/mneves75/farol/actions/workflows/checks.yml/badge.svg?branch=main)](https://github.com/mneves75/farol/actions/workflows/checks.yml)

Farol accepts a job, keeps it through a client disconnect and returns a receipt with the input digest, tests, toolchain, attempt, timing and artifact hash. The server is a Swift executable with a SQLite queue and a local Unix socket. The laptop client can speak JSON or MCP over an existing private SSH route.

**Start in rehearsal.** No administrator privileges, account setup, package downloads, models, network services or system changes are needed for the local demo. The system installer is a separate, gated workflow. A rehearsal does not establish operating-system isolation or certify a particular Mac.

The [verification record](docs/VERIFICATION.md) lists exactly what ran, the observed receipt and the remaining Mac mini gates. Build from source for the checkout commands below. Keep Gatekeeper enabled.

[![Watch the 16-chapter Farol local rehearsal](site/media/farol-en.webp)](https://mneves75.github.io/farol/en/#tutorial)

[Tutorial em português](https://mneves75.github.io/farol/#tutorial) · [English walkthrough](https://mneves75.github.io/farol/en/#tutorial) · [20-second launch film](https://mneves75.github.io/farol/launch-en.mp4) · [Scripts and captions](tutorial/README.md)

## Run one job

On macOS with a recent Xcode toolchain, Swift 6 and Python 3.9+, run from a short checkout path. The demo uses a temporary directory beneath the checkout. The full Unix socket path must fit 103 bytes.

Start by cloning the repository into a new directory.

```sh
git clone https://github.com/mneves75/farol.git
cd farol
```

```sh
swift build -c release -j 4
./farol demo
```

Look for `"verified":true`, a receipt with `testCount=12` and twelve PASS lines. The client independently checks the bytes, hash, names and current enrollment before printing those lines. The demo submits a real Swift fixture to a foreground coordinator, starts a single worker and retrieves the evidence. Its temporary state goes to Trash. If a capacity check fails, free capacity before trying again. Nothing is enrolled.

## Give an agent one job

Use the [guided client workflow](docs/CLIENT.md#guide-one-job-from-a-fresh-agent-session). Save an ID, origin and enrollment epoch, then call `first` once. After any interruption use `follow` with the same values. MCP `verify` checks approved Swift results too. Run `diagnose` to see which checks still need an operator. The agent needs no admin account, shell tool or staging permission.

## Keep the service running

Run these commands in the same checkout as a standard user. The default private directory is `.farol`. Use `FAROL_HOME` consistently in all three terminals to choose a different new directory with an existing parent. The profile is fixed after initialization.

```sh
profile=examples/desired-state.json
./farol configure "$profile"
# Review the proposed path and changes, then use the returned planHash.
./farol apply "$profile" PLAN_HASH
./farol serve
```

In a second terminal run `./farol worker`. In a third terminal use the following commands.

```sh
./farol doctor
./farol capabilities
epoch=$(./farol capabilities | /usr/bin/plutil -extract epoch raw -)
./farol submit "$epoch" first-job canary
./farol status first-job
./farol artifact first-job
python3 -B client/farol.py --local .build/release/farold verify first-job --origin rehearsal --epoch "$epoch"
```

Job submission is asynchronous. Wait for a successful terminal state before retrieving artifacts. Repeating the same request ID and input returns the original job. `ok=true` means the RPC itself succeeded. Check `healthy` for service health and `state` for job success. Never treat a held job as safe to retry until the previous executor is confirmed gone.

## Pick the next step

| Goal | Guide |
|---|---|
| Approve a source bundle, stop work or restore an archive | [Operations and incident response](docs/OPERATIONS.md) |
| Run the sample two-test program | [Native job contract](docs/NATIVE.md) and [Swift fixture](examples/SwiftJob/main.swift) |
| Connect an agent, query JSON or monitor a mini | [MCP client and observer](docs/CLIENT.md) and [agent instructions](examples/AGENTS.md) |
| Preview launchd services, sign a release or remove services | [Deployment](docs/DEPLOY.md) |
| Qualify an offline Linux VM, a local model or attended desktop guidance | [Adapter requirements](docs/ADAPTERS.md) |
| Check design assumptions and qualification requirements | [Original plan](PLAN.md), [source research](EVIDENCE.md), [physical drills](DRILLS.md) |

## Check a clean Mac

```sh
./farol simulate < examples/mini.json
./farol plan
./deployment/farol-install.zsh preview "$PWD/.build/release/farold"
```

The first two commands use only built-in Apple utilities. `simulate` reads a small example from stdin. `plan` reads the Mac **where it runs**. This inventory is separate from rehearsal configuration and signed installation. Exit 0 indicates preliminary eligibility, 2 a blocker, 64 wrong usage, 65 incomplete data. A matching inventory is never authorization to provision a machine. The 27.3 build is a lab reference. System dispatch is gated to the reviewed patch candidate plus operator qualification. Review current patches and repeat the drills before live deployment. Never downgrade to pass a check.

## Verification

[Farol 1.1 changes](CHANGELOG.md) include bounded recovery, a lower-memory client and a faster bilingual site. The [performance record](progress.md) includes raw measurements, remaining limits and the [state models](models/README.md). The website and coordinator are separate deployments.

Run `./tests/verify.zsh` from this checkout with the Swift toolchain and Python 3.9+ available. It serializes host probe checks, installer fixtures, client tests, a release build and preview, Swift tests and an end-to-end exercise. The exercise uses synthetic input and a throwaway encryption key. It verifies actual process restart, approved source execution, evidence, backup, restore and quarantine without configuring the host.

## Scope and limits

- One dedicated operator and one client trust domain. Different SSH keys for the same account are indistinguishable. Local rehearsal uses a single UID and must never host untrusted work.
- The native recipe accepts only a reviewed flat Swift source set. An approval binds the content, named checks and engine. Native code retains the worker's OS permissions. No arbitrary shell tool or automatic release path is exposed.
- The pilot caps inputs at 64 files and 6 MiB, keeps one heavy slot and reserves at least 20 GiB plus a 2 GiB work allowance. The archive has a 256 MiB database limit. Use external storage and retention procedures for larger workloads.
- The operator supplies dedicated accounts, release signing, backup key custody, power and network settings, and any privacy grants. The kit leaves FileVault, SIP and Gatekeeper intact. No hardware recovery, notarization, boot-time login, remote access, model throughput or live desktop control is implied by the local tests.
