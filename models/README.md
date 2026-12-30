# State and safety contracts

[EveryState](https://github.com/mattzcarey/everystate) 0.4.14 and [TLA-ts](https://tla-ts.com/llms.txt) 0.0.24 checked the same bounded specifications. The site uses JavaScript, Swift implements the coordinator and Python hosts MCP. No TypeScript application sources exist. These are checks of abstractions. Replay against real consumers is necessary.

## Reproduce

From this directory with the checkers already available, run both commands for each module. Keep generated traces outside version control.

```sh
for model in Queue Feedback Locale Session Guide; do
  everystate -workers 1 -config "$model.cfg" "$model.tla" || exit 1
  tla -workers 1 -config "$model.cfg" "$model.tla" || exit 1
done
```

Repeat Queue with a separate configuration setting `Limit = 64`. The reference profile uses eight slots and two attempts. The waiting count excludes the one heavy slot. The reported counts below are distinct states **per checker**.

| Model | Transitions | Property | States |
|---|---|---|---:|
| [Queue](Queue.tla) | Submit, cancel, claim, auto-claim, finish, restart, drain, resume, restore, retry, abandon | Bounded waiting count, exclusion of held and active work, restore isolation, two attempts | 113 at eight, 785 at 64 |
| [Feedback](Feedback.tla) | Up to two clicks, asynchronous clipboard completions in either order, timer expiry | A superseded callback cannot own the later confirmation | 11 |
| [Locale](Locale.tla) | Move among four named sections, top or an unknown anchor, then switch language | Destination preserves a supported anchor and otherwise goes to the top | 12 |
| [Session](Session.tla) | New, initialization accepted, ready after notification, dispatch | A tool call requires both handshake steps | 4 |
| [Guide](Guide.tla) | Preflight, ID lookup, submit, interruption, status, local verification | Submit at most once after an explicit `unknown_job`, poll only that ID, require current independent proof | 61 |

## Guided first job

The model follows one canary with two possible IDs. The client pins its expectations before submission. A lost reply or an interruption allows a read of the original job. A missing job after that point requires reconciliation, even if the interruption preceded the send. A successful status still requires matching bytes, test names, origin, ID and epoch, with a fresh check of enrollment.

EveryState accepted synthetic traces for a lost reply followed by verification and an interruption before sending followed by a missing job. It rejected resubmission, polling another ID, skipping verification, accepting a changed epoch and submitting after an ID collision. These checks exercise the model. The consumer tests must check the actual transport and evidence.

Preflight and verification are abstract decisions. The model assumes no concurrent reuse of the selected ID between lookup and submission. It does not prove ID uniqueness, atomicity across RPCs, durable client storage or eventual completion.

## Failing traces in the original design

- **Capacity.** Submit eight jobs, claim one, fill the freed waiting slot, restart the coordinator and request retry after cleanup. The baseline returned nine waiting and zero held. Both checkers reported a violation and EveryState matched the real socket trace through step 13. The corrected model rejects that transition. The Swift regression replays a full queue, verifies refusal twice, cancels one queued ID and retries successfully.
- **Feedback.** Copy, copy again after 1.9 seconds, inspect after a further 770 ms. Timer one used to clear both messages. Both locales now retain the latest label. The model permits completions to arrive out of order.
- **Locale.** Open the other language from the tutorial without navigating the current page, go to the top and switch languages. The old link retained `#tutorial`. Both language directions now clear it. The model samples navigation after hash synchronization.

## Additional implementation boundaries

| Component | States or transition guard | Evidence and limit |
|---|---|---|
| Coordinator | Queued → running → succeeded, failed or cancelled. Expired leases or restart → held. Resolved eligible work returns to queued or ends as abandoned. Completed results can expire. | Dispatch holds the lock and transaction. A proof canary can be inserted and claimed atomically even with a full waiting queue. The model projects committed states and one attempt history. It does not prove fairness, job identity, SQLite crash durability or progress. |
| Enrollment and backup | Unconfigured → preview → approved profile. Export → restore creates a new epoch with admission drained, historical IDs fenced and approvals removed. | Rehearsal covers wrong-key refusal and re-enrollment. Restore is terminal in the safety model. Later operator qualification is outside it. |
| Bundle and receipt | Staged → inspected → approved for a specific engine and test set → revoked or pruned. Completion must match the current lease, tests and artifact. | Client and coordinator checks preserve names, sizes, digests and receipt provenance. The model does not execute a compiler or validate arbitrary programs. |
| Worker and transport | Offline → polling → running with heartbeat → finished or isolated. A lost response means unknown outcome. | Idle probes must leave no new workspace entries. Process death during cleanup needs operator review. Transport coverage includes framing, partial writes and deadlines. |
| Website | System or explicit theme, selected tab, expanded answer, selected chapter, tutorial playing or paused, launch dialog closed or open. | Browser checks cover persistence, keyboard actions, captions, seek and dismissal. Browser scheduling, unsupported APIs and assistive technology require separate checks. |

A bounded search cannot establish every implicit invariant. Keep any new failing input with the behavior that exposed it. The [verification data](../tests.json) preserves the projected baseline trace and browser measurements.
