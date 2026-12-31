# Contributing to Farol

A useful contribution can be as small as a reproducible failure, a clearer recovery step, or a test that catches an incorrect receipt. You can write in English or Brazilian Portuguese. Please follow the [code of conduct](CODE_OF_CONDUCT.md).

## Before opening an issue

Search existing issues for the symptom. If a bug might expose data, grant access or let a job run without approval, follow the [private reporting guide](SECURITY.md). For an ordinary bug, share the smallest synthetic example that reproduces it. Replace machine names, paths, IDs and input data with placeholders.

For new capabilities, describe the operator's task, the permissions it needs and what should happen when a required service is unavailable. Discuss changes to stored data, public commands or account boundaries before investing in a large patch.

## Run a local rehearsal

Use a short checkout path on a development Mac. The Unix socket path must fit in 103 bytes. Use a standard account, a recent Xcode toolchain with Swift 6 and Python 3.9 or newer. The [verification record](docs/VERIFICATION.md) lists the tested environment and disk requirements.

```sh
swift build -c release -j 4
./farol demo
```

Look for `"verified":true`, a receipt with `testCount=12` and the twelve named checks. Use only reviewed, synthetic input. The rehearsal shares your account's permissions. You do not need to enable Remote Login or install system services.

## Verify your change

Start with the smallest relevant check. For a bug fix, reproduce the failure first and add a regression test. Exercise both a valid request and one that should be refused. For example, a process that exits zero after skipping an expected check should fail the [native report contract](docs/NATIVE.md).

| Area | Focused check |
| --- | --- |
| Host inventory | `/bin/zsh -f tests/plan.zsh` |
| Installer decisions, offline | `./deployment/test.zsh` |
| Python client and MCP | `python3 -B -m unittest discover -s client -p 'test_*.py' -v` |
| Coordinator | `swift test -j 4 --filter CoordinatorTests` |

Run `./tests/verify.zsh` for the complete local server suite. Set `FAROL_BUILD_DIR` to an absolute, private SwiftPM scratch directory to keep builds on another volume. Only verification, the demo and the rehearsal use this override. Ordinary `./farol` commands still select the checkout build. The [hardware drills](DRILLS.md) require a separate, authorized test environment. Identify any checks you could not run.

## Send a pull request

Keep one change per branch. Explain the user-visible effect and update the relevant guide or example when behavior changes. Include the commands you ran and their outcomes. Review the diff for local state, credentials and generated files before pushing. Never attach a live queue, archive or recovery key.
