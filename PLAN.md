# Farol • A private Mac mini server for AI agents

**Original architecture and build plan · 29 December 2026**
This document preserves the design before implementation. Use the [current guide](README.md) for shipped commands, limits and manual gates.
Apple silicon · stock macOS 27.3 · one owner · one dedicated mini

**Build the recovery path first.** You should be able to hand the mini a job, close your laptop, lose power overnight, and retrieve either a verified result or a precise explanation of what still needs a human. Start with one approved Mac build, a restorable host profile and a health check from another machine. Let those three things earn every additional service.

[Try the read-only probe](README.md) · [Proposed host profile](examples/desired-state.json) · [Agent instructions](examples/AGENTS.md) · [Failure drills](DRILLS.md) · [Sources and Council](EVIDENCE.md)

## The product in one evening

At 19:00 an agent on the laptop has an unreviewed patch. It asks the mini what it can do. The answer says native build capacity is free, the Linux guest passed its offline smoke test, and the screen is locked. The patch runs only in the guest. A Swift package that needs AppKit waits for review or an approved macOS guest. No agent acquires a human's desktop just because the right worker is busy.

Later you approve the exact source and dependency bundle for a native build. The laptop submits one request and disconnects. At 02:00 the mini restarts. An observer on the management network reports loss of the service and what it can actually see. You perform FileVault unlock when needed. The system worker comes back without a desktop login. It checks whether the interrupted run finished and whether a previous process still owns the work. It publishes one result or reports an uncertain outcome.

At 08:00 you get a small record with the input revision, changed files, toolchain, test count, timing, cause of any retry, artifact hashes and unresolved decisions. You can request the same job again without creating another run. This is the **target experience**. The delivered probe only evaluates the initial inventory. No mini has been provisioned or benchmarked.

### What makes this worth building

* **A live answer for agents.** Ask which jobs can run *now*, under whose authority, with what capacity, at what cost and why the others are unavailable. Generate agent guidance from this answer. Invalidate on reboot, policy change, lock, storage loss or worker failure. Never use documentation to grant access.
* **A portable job.** A sealed input bundle, an allowlisted recipe and an expected result travel together. Queue it locally when the laptop disappears. Allow explicit transfer to another approved node only when data policy, toolchain, trust level and single ownership match. Keep this transfer out of the first release.
* **A rehearsal for tomorrow's outage.** Before a maintenance window, show the exact services that will come back after power, after unlock and after a person signs in. Base that view on dated drills tied to model, build, network path and signed app version. Show unknowns until measured.
* **Autonomy with a stop signal.** A failed job can retain a patch and propose a fix. It cannot modify its own policy, widen a grant, install a dependency on the host, send a message, sign, release or delete someone else's data.

## Decide what belongs on the mini

Apple [retired macOS Server in 2022](https://support.apple.com/pt-br/101601). Several useful services live in macOS today. Build a versioned configurator and an operator interface over them. Keep the sealed system, Setup Assistant, SIP, Gatekeeper, FileVault, firewall and security updates intact. No custom boot image, replacement kernel, silent consent or broad passwordless administration.

| Option | What it solves | Main failure or cost | When to choose it |
|---|---|---|---|
| SSH and a durable terminal session | One trusted person runs occasional commands | A restart loses the session. No result or restore contract | Stop here if disconnect survival is the only need |
| Existing build runner plus stock sharing | Familiar CI and file services | Tied to a CI trust model, job history and login assumptions | Use as a worker adapter when it already provides the right guarantees |
| **Farol on stock macOS** | Private services, native toolchains, resumable work and recovery evidence | One Mac remains one failure domain. Someone may have to unlock it | Recommended for this mini |
| Dedicated Linux worker alongside the mini | Linux-heavy or unreviewed jobs, independent availability | Additional machine and data policy. Cannot replace native Xcode | Prefer it if most demand is Linux or the mini must stay available for interactive work |
| Device management | Repeatable enrollment and managed policies across a fleet | Requires enrollment and infrastructure. Some consent remains interactive | Revisit at the second rebuild where manual setup is materially error-prone |

The useful T3OS ideas are a short setup plan, a machine dedicated to agents, clear operating instructions and a doctor command. Its [alpha installer and trust model](https://github.com/pingdotgg/t3os/blob/d40d76f0d684dceb67251a382da00bfffab57d78/README.md#what-it-does-to-the-pc) suit a different machine. On a mini, identity, signing material, Apple services and native applications are costly to recover. Keep them outside the job workspace.

### Hardware and software boundaries

The planning reference is an M4 mini with 16 GiB, 10 cores and wired Ethernet, matching the documented operating profile available for this project. Verify the actual target and storage at enrollment. The example's 96 GiB free is synthetic. A 2024 or later mini can offer [Always on power connection](https://support.apple.com/en-gb/125517). Older models need their own failure test. Avoid a dependency on a mounted external disk for control state or boot.

Apple lists [27.3 build 26C62](https://developer.apple.com/news/releases/release-20261214e) and [27.3.1 build 26C91](https://developer.apple.com/news/releases/release-20261221i/). Qualify 27.3 for compatibility on an isolated management LAN with synthetic inputs and no internet access. Evaluate the [security patch](https://support.apple.com/en-us/150285) and recheck current signed updates before attaching real workloads. Repeat the entire applicable qualification suite on the exact patched build that will run the service, including 26C91 if selected. Results on 26C62 cannot be carried across. Do not downgrade a newer Mac. Record the exact version, build, chip, toolchain, power options and test date. A version match alone never qualifies a node.

## From Setup Assistant to a working server

The first deliverable runs with system zsh and Apple utilities. The next deliverable should be a small, versioned set of probes and narrowly scoped installation actions. Once the contract is stable, distribute a signed and notarized package containing a prebuilt Swift CLI and services. The owner should need neither Homebrew nor Xcode to manage a server. Install Xcode separately for the native development profile, complete its first launch as an operator and record the developer directory, SDKs and license state.

| Step | Owner action | What the tool must establish before proceeding |
|---|---|---|
| Prepare | Complete Setup Assistant. Create a recovery administrator, keep its recovery material offline, use a dedicated standard account for daily access. Leave personal iCloud and browser profiles off the box | A working local recovery path and tested backup. Confirm host ownership, storage and power |
| Inspect | Run `./farol plan` on the mini as the standard user | Live inventory, blockers, proposed limits and remaining checks. No enrollment from a saved sample |
| Plan changes | Select the private profile. Review a diff separating automatic actions, manual steps, managed settings and unknowns | Present old value, desired value, owner, reversibility, interruption risk and exact probe per setting. Omit secrets |
| Establish access | Connect Ethernet to a segregated management network. Reserve the address. Confirm the firewall and independent console or gateway. Enable Remote Login for named operators only if needed | Verify access from an allowed device and refusal from a separate unapproved test device. Disable remote full disk access. Keep a second working path before changing access |
| Configure power | Select the model-supported restart behavior. Prevent automatic computer sleep on AC for this dedicated role, allow display sleep. Size the UPS for mini, gateway and switch | Record actual wake after outage and after UPS shutdown. Check whether the UPS cycles its output after clean shutdown |
| Provision | Review and authorize the minimal local installer. It creates service identities, private directories, binaries and launchd definitions | Every service runs under its intended identity. No service can modify its binary, launch definition, policy or the administrator's home |
| Prove | Enroll one fixed self-test and inspect from another machine | A receipt from the real execution context without a desktop login, a denied request, and a restore drill before daily use |

**Guard against locking yourself out.** Never alter the only route remotely. If the gateway also loses power, it must recover first. An overlay VPN on the mini is a convenience after boot. Plan the preboot route via another device on the protected network. Prefer Ethernet without a preboot authentication dependency. Restrict paths upstream because ordinary macOS services may be unavailable. Never expose SSH, VNC, model endpoints, previews or an agent gateway to the internet.

**Network worksheet.** Record the actual wired interface, management subnet, address reservation, gateway, authorized owner and observer devices, management route and other active interfaces. Choose a dedicated wired segment containing only trusted management devices. Keep other interfaces disconnected for the lab. Treat native Remote Login as potentially reachable on every interface. A user allowlist does not constrain which networks can reach the service. Require the upstream boundary to deny other sources for IPv4 and IPv6, with no inbound port mappings. Validate on approved test devices before and after restart. If isolation cannot be established, keep Remote Login off and test locally. Retain the actual interface and subnet only in the private enrollment record.

### Desired state and rollback

[The example profile](examples/desired-state.json) describes the intended service set. The current probe does not apply or parse it. Proposed verbs are `inspect`, `plan`, `apply`, `doctor`, `export`, `recover`, `drain` and `uninstall`. Provide stable JSON, schema versions and concise human output. Reject unknown fields, embedded scripts and unrecognized profile versions. Store administrator-approved configuration outside any repository a worker can change.

For each resource implement observe, compare, authorize, change, verify, record and conditional undo. Bind approval to the host, current state digest, plan hash, installer identity and expiry. Re-read on entry. Only a fixed list of operations may run with local administrator authorization. Write intent before a change and verified state after it. Resume by probing the real state. A crash during setup must never be interpreted as a successful installation.

*Example.* The owner selects a no-sleep policy on AC. Capture the original energy setting, show the change and request a supported manual adjustment if no documented automation is qualified. Re-read it. A second plan must show no action. Later the owner sets a new value. Undo compares current state to Farol's receipt and leaves that newer value alone. Report a conflict. Never roll back an OS security update, access grant or FileVault state automatically.

On uninstall, drain work, stop owned services, unregister jobs and remove only reviewed, owned components. Export logs and receipts first. Preserve data, accounts, backups and manual settings unless the owner separately approves removal. A clean rebuild from stock media is the disaster recovery plan.

## Three execution contexts

```text
Owner laptop / machine agent
  |  private SSH, fixed operations, bounded messages and staged input
  v
Local CLI  --->  coordinator and receipt store  <---  read-only health client
                    |      |       |
        native build       |       assisted desktop (one GUI session)
                           |
                   disposable Linux VM

Separate operator installer       Separate observer on the management network
  owns policy and binaries         checks reachability and the last real receipt
```

The control path starts **after FileVault unlock**. The owner can administer the box using native SSH. Agent access uses a separate restricted client identity, no interactive shell, forwarding or general file transfer. Prefer an agent running on the laptop that uses a tiny local tool adapter. It passes framed JSON to a fixed remote operation. Never interpolate prompts into a command line. Gate input length, schema, caller, recipe, project and revision. A real shell granted to that identity would erase the distinction.

| Identity | Runs when | Authority and exclusions |
|---|---|---|
| Local operator and installer | Explicit maintenance | Own binaries, configuration, launchd definitions and service enrollment. No general privileged API |
| Coordinator | System domain after unlock | Own queue, receipts and policy reads. No build scripts, GUI access, signing keys or arbitrary user switching |
| Native worker | Independent system job, dedicated standard identity | Read a vetted snapshot and write a per-attempt workspace. No production credentials, publishing, Keychain assumption or shared login |
| Guest supervisor | Qualified independently | Start a bounded disposable guest. Expose only that job's staged bytes. No account homes, host control sockets, agent forwarding or ambient tokens |
| Desktop companion | Dedicated active, unlocked GUI login | One attended task, consent per relevant app, explicit stop. No shared personal session |
| Observer | Different machine | Read heartbeat age and canary result. No remote administration or recovery credentials |

Use system launchd jobs with explicit `UserName`, fixed absolute paths and clean environments for the coordinator and independent worker. The privileged installer creates identities and directories once. The unprivileged coordinator never switches UID. Keep executables and definitions root-owned. Authenticate local Unix socket peers using OS credentials, bind each endpoint to a role and check authorization on every request. A worker pulls a bounded spec and returns a stream. Only the coordinator writes queue rows. Disable runtime administration through that socket.

Treat even a native build as program execution. Review source revision, generated scripts, plugins, transitive dependencies and toolchain before allowing it. A process sharing a worker UID may access that worker's other files and sockets. Keep one trust domain per native account, run one job at a time, avoid persistent credentials and isolate different trust domains in VMs. A worker's self-report proves little about malicious code. Recompute digests after collecting inert outputs, reject links and traversal, enforce size limits and validate test reports against a fixture or independent consumer. Untrusted output stays labeled.

### Server services

| Profile | Start state | Probe that matters |
|---|---|---|
| Essentials | Required | Private reachability, last successful synthetic job, clock, storage, current backup, recovery path and pending drift |
| Native development | First add-on | Build a pinned, offline Swift fixture and verify the expected test count and artifact. Simulator and UI tests require separate qualification |
| Linux execution | Off | Create an ephemeral guest, demonstrate offline operation and bounded resources, verify cleanup after timeout and startup without a GUI |
| Shared storage | Off | Optional SMB drop zone on separate quota-limited storage with named users. Verify a denied user. Keep queue, secrets and build roots outside it |
| Apple update cache | Off | Optional [shared content only](https://support.apple.com/en-euro/guide/mac-help/mchl3b6c3720/mac) with disk cap if multiple Macs justify it. It does not cache arbitrary dependencies |
| Model service | Off | One pinned model, one request, bounded context, local-only access through an authenticated broker. Test from the actual service identity under memory pressure |
| Interactive help | Off | One dedicated console session, scoped access and a successful stop test. Screen Sharing is independent, private and operator-only |

### Apple-specific traps

Apple [documents FileVault unlock over SSH after restart](https://support.apple.com/en-gb/guide/deployment/dep82064ec40/web) on Apple silicon with macOS 26+, Remote Login and compatible networking. It does not establish cold-start success for this mini, ordinary key-only automation, or availability of third-party software before unlock. Do not cache an unlock password. A missing heartbeat means **unreachable** until an independent signal identifies an unlock prompt. A reachable preboot endpoint does not prove the queue is online.

A [LaunchAgent](https://developer.apple.com/documentation/servicemanagement) and a system daemon have different lifetimes. [The data protection keychain](https://developer.apple.com/documentation/technotes/tn3137-on-mac-keychains) requires user context. Start the headless milestone with a credential-free fixture. Keep agent provider sessions on the laptop at first. When autonomous calling is justified, use a separate approved service identity and scoped broker tested after unlock without login. If credentials are unavailable, hold the job with a reason. Do not copy browser or CLI sessions to the mini.

Apple's [container architecture](https://github.com/apple/container/blob/bdd226e5a20c2557eb091a48ae4551088a0925c8/docs/technical-overview.md) describes the API server as a launch agent. Prove its actual behavior from the intended account with nobody logged in, after logout and after restart. Test a pinned ARM64 image with networking disabled, no host sockets, read-only inputs and a bounded output channel. Verify with a controlled network fixture. If that fails, keep this worker unavailable. Evaluate an entitled [Virtualization.framework](https://developer.apple.com/documentation/virtualization) worker or a separate Linux node. Never silently run an unknown patch on the host. Defer macOS guests until Apple's [current terms](https://images.apple.com/legal/sla/docs/macOS27.pdf), capacity and real toolchain behavior are checked.

For GUI work prefer an API, then deterministic browser automation in a disposable profile, then native application control, then pixels. [Open Skydive](https://github.com/Valen-Team/open-skydive/blob/1f3a4a6790e2b361b432883aa96eebaa65fe51c2/README.md#private-local-mcp-bridge-for-coding-agents) is an optional attended adapter. Keep its private local bridge inside the GUI account. No TCP proxy. Start with guidance or ask-every-time, a synthetic document, offline features, no voice or hosted verifier, and a narrow region. Cropping cannot guarantee keyboard focus. Recheck foreground app, permission, active session and cancellation before every action. Stop on lock, display loss, user switch, denial or timeout. No screenshot retention by default.

On clean 27.3 installations [System & App Protection Override differs from Accessibility](https://developer.apple.com/documentation/macos-release-notes/macos-27_3-release-notes). Use [per-app and per-folder choices](https://support.apple.com/en-us/149699) where offered. Verify screen capture and control separately against the exact signed binary. An upgrade with inherited permission is a poor clean-install test. Keep an unavailable feature disabled. Never edit the privacy database, automate approval prompts or grant broad access to a generic shell.

## The agent interface

Keep `AGENTS.md` short. Expose the same small vocabulary to Codex, Claude Code, mncode and other clients through a CLI, then a local stdio Model Context Protocol adapter when useful. Use `capabilities`, `stage`, `submit`, `status`, `cancel`, `artifact` and `explain`. Never offer an agent a generic shell or a host-settings tool. Bind results to the authenticated caller. Generated guidance contains platform-correct examples, available paths, utilities and their versions, known missing tools, job budgets and evidence rules.

**Input path.** The pilot starts with an operator-staged fixed fixture. For laptop patches, add `stage` over the same restricted SSH transport. Send a bounded manifest and length-delimited regular-file bytes with normalized relative names. For the pilot limit the whole transfer to 128 MiB and 2,000 files, with per-caller storage reservations and a timeout. Reject absolute paths, parent traversal, links, special files, duplicate names and case or Unicode collisions. Fail closed on partial input. No archive extraction or executable hooks. Stream to private quarantine, verify the digest on the server, then return a caller-scoped opaque ID for immutable content. Staging reservations count in the same disk budget as running jobs. Reserve outstanding growth before the first byte and decrement that reservation as the filesystem accounts for actual bytes. After a failed transfer, release the reservation only after confirmed cleanup. Expire incomplete or unattached uploads after 24 hours under the approved retention policy, with the laptop retaining its copy. Pin attached inputs until the job and backup policies release them. Staging conveys no trust. Only an operator may approve the exact digest for a native recipe.

**Proposed exchange, illustrative only.** A client changes its behavior based on the answer. A job refused for lack of isolation stays refused even if the model asks again using a different recipe.

```json
{
  "schema": 1, "boot": "b7", "policyGeneration": 12, "validForSeconds": 30,
  "native.swift.test": {"available": true, "freeSlots": 1, "requires": "approvedBundle"},
  "linux.offline": {"available": false, "reason": "logged_out_probe_missing"},
  "desktop.guide": {"available": false, "reason": "console_locked"},
  "publish": {"available": false, "reason": "operator_only"}
}
```

```json
{
  "requestId": "example-41", "recipe": "native.swift.test",
  "input": "bundle-7", "revision": "revision-A", "expectedTests": 12,
  "timeoutSeconds": 1200
}
```

The example identifiers stand for server-side immutable records. The coordinator resolves them against the approved digest of the source tree, lockfiles, dependencies, recipe and toolchain. The server sets the minimum expected suite. A caller may tighten it. Caller-supplied trust, file paths, executable strings, environment overrides and URLs are invalid. Re-evaluate current capacity and policy on submission and dispatch. A capability response is a hint with a short lifetime, never a bearer credential.

### Job and evidence rules

1. Scope a request ID to its authenticated principal. Commit the canonical request digest and admission state atomically. Same ID and same content returns the original job. Different content under that ID returns conflict. Keep a compact ID, digest and disposition record beyond receipt expiry for the lifetime of that enrollment. An expired result returns an explicit expiry, never a new execution. After restore start a new enrollment epoch, refuse stale submissions and reconcile historical IDs before issuing any replacement. Refusal includes a reason, responsible party and safe next step.
2. Start with **one fixed test** submitted to a supervised worker. Add a local SQLite queue when demonstrating reconnect plus crash recovery. One writer on internal storage, durable transactions, rollback on failure and a bounded backlog. Keep the database off SMB. No Redis, Kubernetes or cluster consensus.
3. Move accepted jobs through queued, leased, running, collecting and a terminal state. Store attempt number, boot generation, heartbeat and lease generation. Use monotonic time within a boot. A new boot invalidates old leases. An expired lease alone does not establish that a process stopped. Reconcile workers and staging first. Fence stale submissions by generation.
4. For pure tests allow one retry in a new directory only after the old run is confirmed dead or isolated. If uncertain, hold for inspection. Never auto-repeat an external write. Claim at-least-once execution for retryable work and one accepted receipt per request. Allow zero successful runs.
5. Stage artifacts inside the same filesystem, close and verify them, then atomically rename to an immutable destination. Commit the manifest after verifying the files. Reconcile files left between rename and transaction. On reboot or restore, recheck digests. Missing evidence cannot yield green. For example, success requires the correct bundle, exit 0, the expected twelve distinct tests and a readable matching result. Eleven tests, skipped tests or a prior run's file fail.
6. Emit a small receipt with job and attempt IDs, boot, policy, source and tool digests, duration, test outcomes, resource peaks, artifact hashes, reason and redacted diagnostics. Keep raw logs local, bounded and short-lived. Return by job-scoped authorization. Do not render untrusted HTML on the control origin.

### Performance on a small Apple silicon Mac

Start at one heavy job, four build threads and two test workers on the reference 16 GiB model. Use the existing `agent-test-lock` if present and qualified in the service context. In a vanilla installation make the scheduler the single admission point, or package the same locking protocol when sharing capacity with external builds. Avoid nested acquisition. Login shell dotfiles do not establish daemon limits. The probe checks a 20 GiB floor. At dispatch require **free space minus all outstanding reservations minus the new job's peak disk allowance ≥ 20 GiB**. The pilot uses the internal Data volume measured by the probe. If a later profile assigns external scratch, enforce its own volume identity and free-space check in addition to the internal reserve. If that volume disappears, stop rather than falling back to internal storage.

| Work | First limit | Signal that changes admission |
|---|---|---|
| Compiler, tests, render or VM | One heavy slot shared across recipes | Stop admitting on elevated memory pressure, serious thermal state, low space or previous job cleanup pending |
| Local inference | Exclusive heavy slot on 16 GiB. Start with one small approved quantized model | Include context cache and workspace. Unload before a build. No silent cloud fallback |
| Interactive desktop | One exclusive screen lease | Pause bulk starts during assistance. Release on user interrupt or session loss |
| Background checks | One short, rate-limited request at a time | Reserve capacity for status, stop and health even under load |

Use memory pressure, swap growth, [thermal state](https://developer.apple.com/documentation/foundation/processinfo), CPU time and wall time. A thread cap is advisory for native code. Use an actual bounded guest when limits must be enforced. Track disk high-water marks and wall energy per completed correct job if a meter exists. Avoid global VM, scheduler or security tuning.

**Experiment.** Fix build, SDK, dependency cache, fixture, test count, power mode and input set. Separate cold from warm runs. Start with the same job outside Farol under the same identity, repeat through the worker, then change only build thread count from 4 to 2 or 6. Compare five paired runs per setting for screening. Run at least 30 observations on each finalist before quoting p95. Include a small status request and one held-out mixed workload. Count all failures, report median, tails, peak memory, swap delta, heat and correct jobs per hour. Break ties in favor of lower heat and memory. Do not upgrade concurrency if correctness regresses, reserve is breached or management becomes unresponsive.

Candidate pilot targets, all unmeasured, are p95 local status under one second while busy, less than 10% median overhead for warm jobs lasting over a minute, a passing canary within two minutes of confirmed OS unlock and zero duplicate accepted results across the fault suite. Retire any target the baseline cannot support and record why. Evaluate [MLX LM](https://github.com/ml-explore/mlx-lm) only on a fixed private task set with reference answers, cold-load time, first token, peak memory and correct answers per minute. Remote reasoning from the laptop remains optional and data-policy dependent.

## Operate it like a server

- **Health.** An independent observer polls a restricted read-only status operation over existing private SSH every 30 seconds and marks three misses unreachable. Distinguish management availability, last completed canary, queue age, storage, backup age and desktop availability. An expired capability cannot be reused. A green TCP connection is insufficient. Run a small offline end-to-end check at boot and periodically when idle.
- **Drift.** Compare observed state with the approved profile daily and after every update. Report changes to access, power, storage identity, tooling, signing identity and privacy behavior. Automatically restart only an owned, previously qualified service with bounded backoff. After three failures in ten minutes stop that service and retain evidence. Never repair permissions automatically.
- **Data.** Internal durable storage holds policy hash, state and receipts. Scratch is per attempt on a verified volume. Delete only terminal, unreferenced Farol scratch according to an approved retention rule. Proposed retention is seven days for logs and 30 for receipts. Preserve results until acknowledged or explicitly expired. Never silently discard a unique patch.
- **Backup.** Reuse an existing encrypted off-host backup service when it passes a restore test. Otherwise configure an owner-controlled encrypted destination. Take consistent snapshots with the [SQLite backup API](https://www.sqlite.org/backup.html) and a matching manifest of immutable inputs, outputs, policy and receipts. Keep recoverable inputs until acknowledged. Exclude transient caches, leases, raw screenshots and provider credentials. Protect recovery material separately. Target at most 24 hours of history loss. A laptop retains unacknowledged bundles and IDs for reconciliation.
- **Restore.** Practice on a clean isolated installation. Disable dispatch, restore the last known valid manifest, re-enroll a new machine identity, rotate obsolete authorizations, quarantine non-terminal rows and reconcile post-backup work against client receipts. Never start two schedulers for the same node. Verify one known artifact, one refused action and a new canary before enrollment. Time this before setting a recovery promise.
- **Updates.** Keep security updates enabled. Drain ahead of planned maintenance, verify backup, record a rollback point for the application, then re-run the boot, consent, toolchain and performance checks. An unrecognized build may report health but cannot admit sensitive work. Keep the prior signed package and compatible database backup. Disable the broken module if downgrade is unsafe.
- **Emergency stop.** Owner drains admission, revokes active leases and cancels workers. Confirm exit and child cleanup before freeing capacity. If control is unavailable use the separate operator path to stop owned services. Preserve queue and receipts. Do not restart pending irreversible work.

## Delivery sequence

Estimates assume one experienced engineer, hardware and a spare test environment available. They are planning ranges in engineering days, not observations or calendar commitments. Stages A through D total **10–17 days** for a narrow pilot. Optional work proceeds only after the earlier gates.

| Stage | Effort | Build in order | Observable exit |
|---|---:|---|---|
| A • Establish the envelope | 1–2 d | Run probe on the actual mini. Capture power and service inventory, verify an off-host backup and monitor reachability from an independent device. Test private recovery | Restart and UPS paths classified. A named operator can recover locally even when the network fails |
| B • Configure one service | 2–4 d | Profile validator, observed state, dry diff, root-owned service installation, receipt log, manual steps, conditional undo, a canary observed over SSH and a clean restore of the profile and fixture | Restore passes. A second apply is empty. One drifted value survives undo. A logged-out system job returns its UID and a known fixture |
| C • Deliver one job | 4–6 d | Fixed private submit/status path, coordinator, native adapter, SQLite records, artifact collector and laptop client | Disconnect, reboot, replay within the current enrollment and stale result drills pass. Post-restore replay is gated in stage D. No shared login, cloud key or GUI required |
| D • Make it recoverable | 3–5 d | Continuous canary monitoring, consistent queue backup and full disaster restore, drift, drain, capacity experiment, signed pilot package and removal path | Restore on clean state, pass all core drills, record performance limits and complete a 72-hour soak |
| E • Isolate unreviewed code | 3–6 d | Evaluate Apple container headless behavior, provide a bounded guest and offline dependency staging | Unknown patch executes only in a verified disposable environment or is rejected |
| F • Add one optional service at a time | 2–5 d each | Desktop guidance, local inference, shared storage or content caching, ordered by actual demand | Per-service negative test, performance envelope, retention and uninstall all pass |

Start with modules for **inventory and desired state**, **installation and receipts**, **job contract and storage**, **worker adapters**, and **operational drills**. Keep policy decisions in the coordinator. Use Swift and native APIs when a persistent service becomes necessary. Prototype comparisons and smoke tests with stock scripts. Avoid maintaining separate policies in shell, Swift, a prompt and a dashboard. A menu-bar app can come later if the CLI and recovery log prove too difficult to operate.

### First engineering tickets

1. Record the exact target with the supplied probe and a versioned worksheet. Confirm it is safe to use a spare test installation. No destructive test on a machine already serving jobs.
2. Build the no-network fixture and a system launchd job that runs as the intended native identity. Emit a canary result to a dedicated directory. Verify it from a second device after unlock with the GUI logged out.
3. Back up the fixture and profile, restore onto a blank test install and verify the canary independently. Implement one resource diff for that job. Demonstrate first install, no-op reapply, drift conflict, failure halfway through install and removal. This is the template for every future service.
4. Add authenticated submission of that exact fixture, request deduplication and the independent verifier. Deliberately lose the client connection and the worker. Produce a receipt from each path.
5. Restore the complete queue, profile, fixture and artifacts onto a blank test system and compare receipts. If this fails, spend the next iteration on recovery. Leave models, desktop control and additional server roles off.

**Decision.** Run the headless canary experiment first. If it fails because the required workload genuinely needs a GUI, classify that workload as attended and keep the server headless. If the requirement is zero human intervention after a total outage, add a separately recoverable second worker for eligible jobs. Do not promise that a single FileVault-protected Mac can meet that requirement.
