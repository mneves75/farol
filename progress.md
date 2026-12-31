# Farol 1.1 · performance and recovery

The review started from `b44d00f` and the corresponding Pages tree `07148fe`. The numbers below are lab observations. [Machine-readable samples](tests.json) include every recorded shift in the cold comparison, including shifts after input. [Model boundaries](models/README.md) explain which properties were checked.

## Guided workflow after 1.1

Compared the agent experience against [T3OS at e39b6ea](https://github.com/pingdotgg/t3os/tree/e39b6eab55e4acf4ff8c6ed42a467356d4a09e70). The implementation starts from Farol `d447188`. It preserves the existing Swift gateway, operator approval and one heavy slot. Five behaviors drove the work.

- A transport trace showed one submission even when its reply disappeared. Only status on that ID followed. A missing record requires operator reconciliation.
- An altered byte, omitted or reordered Swift test, stale epoch or imported receipt fails the independent check. The demo now prints the lines matched by the client.
- An export alone cannot demonstrate restore. A queue that entered maintenance between two artifact reads initially produced a false positive. The final health read now catches drain, held work and enrollment changes.
- The observer accepted a held queue with a contradictory healthy flag. The window checker accepted a Boolean in place of zero. Both fixtures now fail closed.
- An interrupted install could recreate a missing verified directory. A later repair could lose its own authorization after interruption. Journal replay now checks ordered steps and observed state. Synthetic writes cover recovery before and after a resource lands, including a two-registration repair.

[CI at 4c528ab](https://github.com/mneves75/farol/actions/runs/52793651047) passed both jobs, including the new end-to-end restore comparison and the verified demo. Locally the full suite could not acquire a slot. The offline installer, Python tests, bounded model and six synthetic observation windows passed. No physical drills ran.

See [the client workflow](docs/CLIENT.md), [installer history](docs/DEPLOY.md#inspect-maintenance-and-resume) and [hardware drills](DRILLS.md). The clean monitoring window is separate from disruptive tests. The performance experiment remains conditional on measurements from a dedicated machine.

## Decisions and acceptance criteria

1. Reproduce failures before editing. Use the coordinator’s own frames, SQLite state after restart, Chrome's network and layout events, subprocess exit codes and the actual CI step logs. A successful process exit alone cannot prove a job ran.
2. Preserve admission, approval, result verification, backup restore and the single heavy slot. A repeated retry at capacity must leave the same held ID and attempt count. Free exactly one slot and retry successfully.
3. Compare a fixed 6 MiB submission before and after. Verify every byte at the receiving end. Preserve the request deadline and treat a dropped connection as an unknown outcome.
4. Load both public routes on phone and desktop with a cold cache. Measure the document before scrolling separately from deliberate playback. Test long translations, unavailable clipboard, repeated actions, theme persistence, tabs, seek, captions and dialog dismissal.
5. Keep the existing verification surface. Verify the generated version, commit and bytes. Reject an HTML fallback served with HTTP 200. Ship only after the candidate and target have passed the release process.

## Observations

| Workload | Baseline | Candidate | Interpretation |
|---|---:|---:|---|
| Portuguese initial transfer | 177,417 B | 49,807 B | 71.9% smaller |
| English initial transfer | 176,084 B | 49,567 B | 71.9% smaller |
| Median first contentful paint | 620 ms | 270 ms | 56% faster onset |
| Median largest contentful paint | 620 ms | 398 ms | 36% lower |
| Worst unexpected layout score | 0.0114803 | 0 | Copy feedback stayed put |
| Seven local stage exchanges | 114,695 writes | 923 writes | 124× fewer write calls |
| Median time per exchange | 256.19 ms | 52.43 ms | 4.89× in this sample |
| Peak benchmark process RSS | 172,408,832 B | 113,229,824 B | 34% lower on macOS |
| Local HTTP fixture, twenty 1 KiB ranges | 277,292,220 B read | 20,480 B read | 13,539× less file data read |
| Idle decorative animations after 1.55 s | 13 | 0 | Finite cue, static result |
| First CI comparison, server / site | 99 s / 43 s | 95 s / 26 s | Single runs on different hosts |

The local client sent the same 8,388,691-byte frame to a Python child seven times. The child returned a digest. Timings include process creation. Nonblocking 64 KiB writes let a writable pipe accept a partial chunk within the original timeout. Numeric validation happens during decoding. Peak RSS includes the benchmark fixture and Python runtime. The process samples came from a busy shared machine. Recheck tail latency on a dedicated mini before sizing capacity. See [Python JSON decoding](https://docs.python.org/3/library/json.html) and [nonblocking descriptors](https://docs.python.org/3/library/os.html#os.set_blocking).

The worker hashes the same inputs incrementally and gives compiler probes a disposable home. Clean exits no longer accumulate version-probe directories. An abrupt kill can still leave a directory for operator reconciliation. The snapshot now adopts the [SQLite allocation](https://www.sqlite.org/c3ref/serialize.html) through [Foundation's custom deallocator](https://developer.apple.com/documentation/foundation/data/init%28bytesnocopy%3Acount%3Adeallocator%3A%29). The encrypted backup still requires memory for its output. Empty polls skip queue queries. Busy polls fetch only IDs and recipes until a candidate is eligible. A 64-job synthetic SQLite fixture with 256 names per job fell from 1,350 to 69 µs for query materialization. This excludes Swift dispatch.

## Browser evidence

Use Chrome with disabled cache, 150 ms latency, 200,000 B/s down and 93,750 B/s up. Serve both builds under the same loopback prefix with gzip level 6 for text. Measure `Network.loadingFinished.encodedDataLength` before interaction and inspect `layout-shift` entries from a buffered PerformanceObserver. Each build used three fresh runs per language and width at 375×812 and 1440×900. Light, dark and light were tested in that order. The first run exercised the main flows. Additional recordings covered 390×844. Browser byte counts exclude the cost of the lower network layers. Request-header estimates are unsuitable for claims about actual upstream wire bytes.

| Pass | What changed and why |
|---|---|
| Stress | Let unbroken chapter names, FAQ questions and resource titles wrap. Keep timestamps intact. Denied clipboard access selects the commands. |
| Layout | Use system fonts, reserve video aspect ratios and initial SDK panel states, give feedback a fixed-width live region and pin the locale icon. The transcript and FAQ move following content only when deliberately expanded or collapsed. |
| Mobile | Provide 44 px touch boxes, gate hover effects, preserve zoom, add safe-area space and constrain modal scroll. Chrome emulation covered both languages from 320 to 1440 px. Physical Safari remains untested. |
| Motion | Stop idle animation work, retain reduced-motion support and make frequent theme and keyboard operations immediate. |
| Final polish | Keep chapter focus visible within the scroller, use a contrasting outline on the dark console and reduce code padding on narrow screens. |

The build inlines the small theme bootstrap and minified CSS with exact CSP hashes. The [poster is deferred](https://developer.mozilla.org/en-US/docs/Web/API/Intersection_Observer_API) until the tutorial approaches the viewport. UI SDK still owns tabs and accordion behavior. The four original videos, caption files and downloads remain available. In the first seek and film preview, partial media traffic stayed near 2.7 MB. The 50% goal holds for the cold landing page only. [Chrome performance guidance](https://developer.chrome.com/docs/modern-web-guidance/guides/performance/performance), [layout shift guidance](https://web.dev/articles/optimize-cls) and [Vercel interface guidance](https://vercel.com/design/guidelines) informed the checks.

## Delivery and limits

The [baseline CI run](https://github.com/mneves75/farol/actions/runs/52662147344) and [first PR run](https://github.com/mneves75/farol/actions/runs/52687594381) ran the same browser matrix. The browser step took 28 s and 12 s respectively. [Sparse checkout](https://github.com/actions/checkout) excludes the site from the server job. At the baseline commit it selected 258,227 of 50,417,613 tracked bytes. This is a file-size estimate, excluding Git compression and history. A [second run](https://github.com/mneves75/farol/actions/runs/52688403539) took 106 s for the server and 36 s for the site, with 23 s in the browser step. Both passed. The server timing does not establish a speedup.

The [hillclimb method](https://github.com/cursor/plugins/blob/main/pstack/skills/poteto-mode/playbooks/hillclimb.md) favors measurable gains with a fixed workload. A 100× application, memory or suite improvement was not demonstrated. Physical lines across tracked Swift, JS, MJS, CSS, Python, Zsh, shell and the launcher increased from 4,595 to 4,845, including checks and release tooling. Removing half the code would need a separate equivalence argument. The history at the baseline had two feature commits and no standalone fix commits. The regression inventory covers the reproduced traces and existing recovery checks. It cannot establish an exhaustive history of defects.

Keep approvals, resource limits, recovery, signatures and receipts deterministic. The optional local model can explain a redacted incident or operator-supplied evidence. No model can decide whether to approve or retry a job. This is consistent with [Anthropic’s agent design guidance](https://www.anthropic.com/research/building-effective-agents). Keep learning from actual queue wait and memory pressure on the target host. Revisit the two-second idle poll only with end-to-end wait measurements.

No production or system-mode qualification is implied. The previous Pages tree is retained in Git. All 22 public files from `07148feeb3328fa35da5252acd1f4083707287de` matched the live site before publication. Keep that reference until the new release passes verification.

## Observation reader after 1.1.0

Compared with `d447188` on an M5 Pro running macOS 27.4 and Python 3.15.3, the offline reader used less CPU in all 18 paired runs. It reuses one strict JSON decoder and leaves command-specific imports until needed. The bounded reader already supplies one complete line. RPC and MCP still validate their own frames.

| Synthetic observations | Median CPU before → after | Median peak RSS before → after |
|---|---:|---:|
| 8,641 over 72 hours | 66.14 → 44.96 ms | 20.78 → 16.58 MiB |
| 86,401 over 30 days | 824.04 → 494.65 ms | 20.72 → 16.55 MiB |

One warmup preceded nine alternating pairs of `soak.main` calls over identical in-memory JSONL using `time.process_time_ns()`. Five more alternating pairs measured fresh CLI processes with `/usr/bin/time -l`. See [inputs and raw measurements](tests.json). Host contention made wall times noisy. These measurements exclude the observer, SSH and server execution. Synthetic timestamps do not qualify a real 72-hour run.

The original and updated readers agreed on output and exit status for 150 fixed cases and 2,500 seeded mutations on each of Python 3.9.6 and 3.15.3. The new stream test checks exactly 16,384 bytes including LF and rejects excess, truncation, duplicate nested keys and non-finite values after a valid record.

An offline Blood 0.0.27 prototype passed type checking. Its [RFC 3339 parser](https://github.com/anomalyco/blood/blob/v0.0.27/std/time.blood#L548-L555) maps a month-end leap second to the following second. Farol returns invalid evidence for `2016-12-31T23:59:60Z` and accepts `2017-01-01T00:00:00Z`. Keep one production classifier until a native version matches the input contract and demonstrates an end-to-end improvement.
