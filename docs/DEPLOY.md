# Installing the Farol system services

This is an operator-run kit for a dedicated Mac. **Only the offline path has been exercised here.** No release signature, notarized build, accounts or host qualification come with the source. Keep the Mac on an isolated management network and use synthetic inputs until the [qualification drills](../DRILLS.md) pass on its exact build.

## Preview without privileges

Supply an existing macOS executable. The preview hashes it without executing it. For example, after building the release binary, run these commands from the repository root.

```sh
./deployment/test.zsh
./deployment/farol-install.zsh preview "$PWD/.build/release/farold"
```

The preview lists the fixed destinations, owners, modes and SHA-256 digests. It reads no accounts, launchd state or receipt. The test uses `/bin/echo` as inert input, an in-memory journal and synthetic resource reads and writes for first install, interrupted apply, reapply, changed state and removal. Neither command establishes release trust or checks the Mac's readiness.

## Prepare an approved release

1. Retain independent console access, verify a recovery administrator and encrypted backup, and review the [manual host and network checks](../PLAN.md). Run `./farol plan` as a standard user on the intended Mac. The installer leaves FileVault, login, network settings, TCC, power, toolchains, backups and user accounts under operator control.
2. Pre-provision four dedicated local standard users. The installer requires distinct UIDs of at least 501, different from the operator, outside wheel and admin. Confirm their actual privileges, groups, home isolation and lack of credentials separately. Do not permit interactive agent sessions. Configure any restricted remote route separately using the [client guide](CLIENT.md).
3. Have the release authority supply an approved Developer ID signed and notarized `farold`, its Team ID and the reviewed kit. Pin the authority's **public** verification key independently at `/private/etc/farol-release.pem`. Keep signing keys off the mini. The authority signs the exact stdout of the following command, including the final newline, with a detached SHA-256 signature compatible with `openssl dgst -sha256 -verify`. Store the binary signature as `deployment/release.sig`.

   ```sh
   ./deployment/farol-install.zsh manifest /absolute/path/to/signed/farold
   ```

4. Stage the release in a separate root-owned directory, for example `/usr/local/share/farol-release`. Include `farold`, executable `probe.zsh`, `examples/desired-state.json`, and `deployment/` with the executable installer, signature and both plists. On a clean Mac, have the operator create `/usr/local/libexec` and any missing parents as root-owned 0755 directories before planning. Use root-owned paths without symlinks, extended ACLs or group/other write access, including ancestors. Use a separate location from the installed payload. Keep this release for verification and removal.
5. Before executing the installer with privileges, independently authenticate its bytes against the operator-approved release. A script's own checks cannot establish initial trust in the script. Verify the signed manifest again as an unprivileged user. In a shell with `pipefail` enabled, run the following with the staged files readable.

   ```sh
   release=/usr/local/share/farol-release
   tool="$release/deployment/farol-install.zsh"
   cli="$release/farold"
   "$tool" manifest "$cli" | /usr/bin/openssl dgst -sha256 -verify /private/etc/farol-release.pem -signature "$release/deployment/release.sig"
   ```

The manifest covers the installer, CLI, probe, profile, launch definitions and requested resources. The live commands also require successful code-signing checks against the supplied Team ID and Gatekeeper assessment. Resolve any refusal through the release authority. Keep protection settings enabled.

**Profile selection happens before signing.** Use the exact checked-in `examples/desired-state.json` for the base release. For a dedicated [optional adapter](ADAPTERS.md) release, the authority may change only `services.linuxGuest`, `services.localModel`, or both from `"disabled"` to `"qualified"` in that staged file. Preserve every other byte, including whitespace and the final newline. The installer accepts only those four digests. A flag alone grants no adapter capability. Provision qualification evidence and assets independently and keep them outside the installer. Changing the installed profile in place triggers drift.

## Plan, approve and verify

Set `team` to the independently verified ten-character Team ID. Use a local maintenance window with one operator. Keep the release variables from the preceding step.

```sh
sudo "$tool" plan "$cli" "$team"
```

Read each line and confirm the observed and requested values. A new installation requires all managed destinations and job labels to be absent. A conflict stops the operation. The printed approval binds the requested operation to the Data volume, OS build, account UIDs, initiating sudo UID, release, receipt and observations for ten minutes. It is a change detector. Administrator authorization comes from sudo. Only after approval, copy the full `expiry.digest` value into `approval` and run the following.

```sh
sudo "$tool" apply "$cli" "$team" "$approval"
sudo "$tool" verify "$cli" "$team"
sudo "$tool" plan "$cli" "$team"
sudo /usr/local/libexec/farol/farold --system doctor
```

The second plan should report `phase=complete changes=0`. A fresh approval for that plan results in a no-op. Applying a changed or expired plan fails. The installer locks, rechecks the plan, records intent before each operation and re-reads the result. The root-only journal is `/private/var/db/farol.install`. An adjacent lock file serializes changes.

| Resource | Ownership and purpose |
| --- | --- |
| `/usr/local/libexec/farol` | Root owns the directory, `farold` and `probe.zsh`, all 0755 |
| `/private/var/db/farol` | Root owns the 0755 directory and 0644 `profile.json` |
| `run`, `state`, `work` beneath it | `farolcoord` owns run 0755 and state 0700. `farolworker` owns work 0700 |
| `/Library/LaunchDaemons/local.farol.coordinator.plist` | Root 0644. Runs `farold --system serve` as `farolcoord` |
| `/Library/LaunchDaemons/local.farol.worker.plist` | Root 0644. Runs `farold --system worker` as `farolworker` |

Both services run in the system domain after unlock. Only launchd starts them. The owner uses sudo for administrative RPCs through the installed CLI. The restricted `farolclient` and observer `farolwatch` use `/usr/local/libexec/farol/farold --system rpc`. The system socket is `/private/var/db/farol/run/control.sock`.

Verification compares the files, owners, modes, launchd paths, process UIDs and arguments, then checks for a system doctor response and recent worker contact. A fresh system starts drained and unqualified. Review doctor blockers and run the canary, denial, restore and logged-out boot drills separately. Installation alone does not authorize jobs.

## Inspect maintenance and resume

Use the authenticated kit that started the operation. The read-only history command checks the same signature, host and account bindings as a plan. It prints each approval’s ordered steps and the events with their plan fingerprint, UTC time and operator UID. It compares the journal with current resources even when a removal is waiting for the coordinator. The plan still enforces the drain check. It grants no approval.

```sh
sudo "$tool" history "$cli" "$team"
```

| Output | How to read it |
| --- | --- |
| `previous` / `target` | Last completed version and requested version. Each version is the SHA-256 of the signed manifest, including the installer. `none` means no completed installation or a removal target. |
| `verified` / `seen` | Last confirmed resource state and fresh observation. A match alone cannot prove a previous operation was authorized. |
| `unconfirmed` | The operation whose intent was recorded before interruption. It may already have written its resource. |
| `pending` / `final` | Remaining creates or removals in order, and any outstanding final service or removal check. Zero file changes alone does not prove completion. |

After interruption, run `plan` for an apply or `plan-undo` for a removal. Review the new observations and authorize that exact plan again. If the outstanding write already matches its target the installer records the observation and skips the write. Other steps must still match their last verified state. A missing verified file or an unexpected matching file with no recorded intent blocks resumption. Once a completed installation loses a launchd registration, a new approved apply can recreate it. After interruption, only the registrations missing in that approved repair may still be absent. A coordinator lost during removal without verified removal still requires supervised reconciliation.

**Restart during installation or removal.** Both launch definitions use `RunAtLoad`. A reboot after writing a plist can register a service before its recorded intent. A reboot during removal can bring back a job whose unload was already verified. Both look like external drift. The installer stops in either case.

Fence client traffic and preserve the journal. Have the operator compare the signed plist, label, executable, owner and running process with the last verified state. Confirm the queue is drained and idle and that no executor is still working. If the job is proven to belong to this installation and the journal requires it absent, the operator can authorize unloading only that registration during the maintenance window. Re-run the original plan and review the new approval. If ownership or idle state is uncertain, keep the installation fenced for recovery.

Keep the journal and original release intact. A different kit cannot take ownership. A v2 mismatch reports the recorded and reviewed digests for handover. The older v1 receipt combined the installation and release into a single hash, so the new kit cannot recover its release version. Use the original signed kit to verify or remove that installation. The journal uses append-only writes without a disk flush guarantee. A lost intent after power failure, damaged history or drift requires operator investigation. Never delete the journal to force a reinstall.

## Removal

Before removal, stop client traffic and let queued work finish or cancel it with authorization. Drain, wait for active work to finish, reconcile held work and export the queue backup, artifacts, logs and receipts. Preserve the signed release. Keep other operators from resuming dispatch during this window.

```sh
sudo /usr/local/libexec/farol/farold --system drain
sudo /usr/local/libexec/farol/farold --system doctor
sudo "$tool" plan-undo "$cli" "$team"
```

Check each removal and obtain separate approval. The installer requires `drained=true` and integer zero for each of `active`, `held` and `queued`. It checks again immediately before stopping each service. Set `undo_approval` to the new value.

If the coordinator cannot answer, removal stops. Restore the approved coordinator under operator supervision, inspect the queue, reconcile outstanding work, drain to idle and obtain a new plan. There is no automatic forced removal. After the installer has already verified and recorded coordinator removal, an interrupted undo can continue with the remaining files.

```sh
sudo "$tool" undo "$cli" "$team" "$undo_approval"
sudo "$tool" plan-undo "$cli" "$team"
```

Expect `phase=removed changes=0`. Undo unregisters worker then coordinator and unlinks matching launch definitions, executables and profile. It keeps all directories, queue, work data, accounts, backups, journal, lock and manual settings. Drift blocks removal. An interrupted undo can be re-planned. There is no automatic in-place upgrade, reinstall over retained data, package distribution or disaster restore in this installer. A damaged journal or service that cannot be identified safely requires supervised recovery on an isolated installation.
