# Native Swift jobs

Use a dedicated, credential-free worker account with an existing private workspace and an operator-selected Swift toolchain. The worker invokes `/usr/bin/swiftc` in Swift 5 language mode and records the result of `swiftc --version`. Qualify the active toolchain on the worker before use. The built-in `canary` compiles the same twelve checks on every run with no external source or package dependencies.

For `swift.test`, review the complete source and approve its digest and ordered test names before dispatch. The example in [examples/SwiftJob](../examples/SwiftJob/main.swift) expects `sum` followed by `reverse`. Stage a flat directory containing `main.swift` and any supporting Swift sources. The runner accepts filenames matching `[A-Za-z0-9][A-Za-z0-9_.-]{0,89}\.swift`, rejects case collisions and excludes `Package.swift`. It never runs a package manager, dependency resolver, shell script or build hook.

## Report contract

Run all checks in one executable. For each passing check, print the literal prefix `PASS `, the case-sensitive name and one LF. Use unique names matching `[A-Za-z0-9][A-Za-z0-9_.-]{0,63}` within the admission policy. Exit zero only after all checks pass. The example's entire stdout is

```text
PASS sum
PASS reverse
```

The worker compares the complete byte stream with the approved sequence. An absent, reordered, repeated or extra line, any other stdout, more than 1 MiB, a signal or a nonzero exit fails the job. The artifact is that verified report encoded in base64. Stderr goes to `/dev/null`. For diagnostics reproduce the approved input privately on a development machine.

## Execution boundary

Each attempt has a unique mode-0700 working directory, isolated home and temporary directory settings, an explicit environment, closed inherited descriptors and no interactive input. The version check, compile and test share a monotonic deadline. Cancellation and deadline checks interrupt the child process group. The compiler receives the worker's parallelism setting via `-j`. The runner removes its attempt directory after execution and reports cleanup failures.

Native jobs have the worker account's permissions. They can access reachable files and networks, spawn independent processes or fabricate reports. Process groups and compiler settings cannot enforce network, disk or CPU isolation. The fixture needs no network. Enforce offline access separately when required. Keep unreviewed sources out of this recipe, including when no guest is available.
