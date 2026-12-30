# Decision record • 29 December 2026

The proposal assumes one dedicated Apple silicon mini controlled by one owner. No access to the target, production changes or new accounts were needed. The planned guarantees require the physical tests in [DRILLS.md](DRILLS.md).

## What the reference projects actually provide

| Source checked | Evidence | Decision |
|---|---|---|
| [T3OS README at d40d76f](https://github.com/pingdotgg/t3os/blob/d40d76f0d684dceb67251a382da00bfffab57d78/README.md) and [security model](https://github.com/pingdotgg/t3os/blob/d40d76f0d684dceb67251a382da00bfffab57d78/SECURITY.md) | Alpha 0.0.8 configures Ubuntu on x86 hardware. Its installation erases the target. Its agents share control of the machine, including passwordless administration | Take the dedicated-host experience, onboarding and diagnostic commands. Keep macOS intact, isolate jobs and make removal and restore testable |
| [Open Skydive at 1f3a4a6](https://github.com/Valen-Team/open-skydive/blob/1f3a4a6790e2b361b432883aa96eebaa65fe51c2/README.md#models-privacy--controls) | The project describes v0.6.7, local speech and OCR, action approval and a private socket. Selected hosted modes transmit screenshots or task context. Hiding the app can stop the bridge | Optional attended companion. Prove permissions, focus, cancellation and data flow. No claim that its UI works at the login window or under 27.3 |
| [Apple container at bdd226e](https://github.com/apple/container/blob/bdd226e5a20c2557eb091a48ae4551088a0925c8/docs/technical-overview.md) and [command reference](https://github.com/apple/container/blob/bdd226e5a20c2557eb091a48ae4551088a0925c8/docs/command-reference.md) | Lightweight Linux VMs, a launch agent API server and configurable CPU, memory and mounts. A client app's sandbox is not inherited by the services | Test from the real identity without a GUI. Explicitly scope mounts and network. Installed command does not establish readiness |
| [Apple Virtualization](https://developer.apple.com/documentation/virtualization) and [MLX LM](https://github.com/ml-explore/mlx-lm) | Native VM APIs and Apple silicon language-model tooling exist | Evaluate separately. Neither demonstrates throughput, headless suitability or fit on a particular mini |

These are upstream descriptions, not results from executing their installers. The three pinned documents matched their default-branch content during this research. No project code was installed.

## Apple evidence that changes the design

- **Scope.** [Server discontinuation and migrated features](https://support.apple.com/pt-br/101601) establish which services can be reused. [Remote Login](https://support.apple.com/guide/mac-help/allow-a-remote-computer-to-access-your-mac-mchlp1066/27/mac/27) has a user list and a separate remote full disk access option.
- **Version.** [27.3](https://developer.apple.com/news/releases/release-20261214e) shipped December 14, 2026 as 26C62. [27.3.1](https://developer.apple.com/news/releases/release-20261221i/) shipped December 21 as 26C91 and includes [security fixes](https://support.apple.com/en-us/150285). These are test coordinates. Revisit the signed patch list before deployment.
- **Model.** [Apple's model list](https://support.apple.com/en-am/102852) distinguishes the 2024 and later minis from earlier Apple silicon models. [Power-on when connected](https://support.apple.com/en-gb/125517) requires a supported model and 26.5 or newer. [Restart after power failure](https://support.apple.com/en-am/guide/mac-help/mchlp1168/27/mac/27) has different semantics. A clean UPS shutdown may leave power continuously supplied.
- **Unlock.** [Apple Platform Deployment](https://support.apple.com/en-gb/guide/deployment/dep82064ec40/web) describes SSH unlock after restart with Remote Login and eligible networking. It lists unauthenticated Ethernet and limited previously joined Wi-Fi configurations. Automatic login is [disabled with FileVault](https://support.apple.com/en-euro/guide/mac-help/mchlp1158/27/mac/27). Treat preboot address, identity verification and the real recovery sequence as separate tests.
- **Identity.** [Service Management](https://developer.apple.com/documentation/servicemanagement) distinguishes login and system services. The local `man launchd.plist` entry for `UserName` describes the system domain. [TN3137](https://developer.apple.com/documentation/technotes/tn3137-on-mac-keychains) rules out reliance on a user data protection keychain in a daemon. Verify on the chosen build.
- **Consent.** The [27.3 release notes](https://developer.apple.com/documentation/macos-release-notes/macos-27_3-release-notes) and [Apple's permissions guide](https://support.apple.com/en-us/149699) describe new app and folder choices. A previously approved installation may behave differently. Do not assume an automation app qualifies for an entitlement.
- **Distribution.** Check [Developer ID](https://developer.apple.com/help/glossary/developer-id-certificate/) availability, [macOS terms](https://images.apple.com/legal/sla/docs/macOS27.pdf) for the precise guest use and applicable model licenses before shipping, redistributing or scaling. No legal or signed-package qualification was performed here.

## Council and decisions

One independent round used the public request and the same initial draft in two empty working directories. These advisory sessions were read-only by protocol. The CLIs did not provide a general OS sandbox. No repository, credentials, target state or private fleet details were included in the prompts.

- **Pi, GPT-6.3 Astra high** returned *ship with changes*. Its strongest point was that outage recovery is the product test. It identified a missing mechanism for running work under different identities, dependency provenance and the need to restore onto a clean host. Adopted.
- **Claude Fable 5.2 high** returned *ship with changes* but exceeded the 400-word reply limit. Its response is retained as supplemental advice, excluded from the formal round. Its strongest objection was investing in a custom daemon and signed app before proving useful server services. Adopted a probe, fixture and service-by-service progression. It also proposed an auto-login profile with FileVault off and early device management. Both were declined for the pilot. Apple documents more than Ethernet for remote unlock, so its Ethernet-only recollection was discarded.

The lead chose a small host configurator, a separate control plane on the laptop for initial AI reasoning, and a durable worker on the mini only after the canary passes. Persistent queueing earns its place when a restart can occur between submission and receipt. Restore and deletion boundaries have priority over a dashboard, agent count or model size.

## Implementation Council and code review

A separate implementation round used Claude Fable 5.2 and Pi with GPT-6.3 Astra. Both returned *ship with changes*. Both challenged identity behind a forced SSH command. The resulting pilot uses one client principal and a separate observer, with no promise of key-level identity. Fable called for rechecking the approved bytes in the worker. Astra pointed out that package resolution can execute code and that a lease can expire while a process remains alive. The native worker compiles reviewed flat Swift files, and the coordinator holds the slot after loss of contact.

A subsequent focused Claude review of selected implementation paths declined system readiness. It identified missing operating-mode provenance, unsafe assumptions in the undo check and a lack of result expiration. See [the fixes and local evidence](docs/VERIFICATION.md). This review covered a subset of code. No live installation or post-fix system certification was performed.

## Six-month failure forecast

| Trigger | Consequence | Cheapest early experiment |
|---|---|---|
| An unexpected outage leaves both the network gateway and Mac waiting for intervention | Remote jobs silently stall | Rehearse real power return on spare hardware and time every dependency |
| A vendor tool relies on an interactive login or inherited privacy grant | Green health page, unusable worker | Clean user, no GUI, no login keychain, run a real fixture and deny one grant |
| Simultaneous builds, a model and an external drive exhaust resources | Swapping, missing outputs or writes onto the startup disk | Serialize first, simulate low disk and missing volumes, measure before increasing parallelism |

**Recommendation.** Run the experiment first. Retain the simpler SSH workflow if persistent work, restore and isolation do not justify their upkeep.
