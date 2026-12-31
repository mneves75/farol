# Changelog

## Unreleased

- Reduce CPU time and peak memory when summarizing observer logs. The offline reader reuses the strict JSON decoder and skips loading the transport and argument parser. No new runtime is required.

## 1.1.0 · release candidate

- Keep a recovered job held when all waiting slots are full. Free one slot before retrying.
- Isolate compiler probes, avoid copying serialized snapshots and skip redundant queue and staging work.
- Batch nonblocking client writes and validate non-finite numbers during JSON decoding.
- Preserve the latest clipboard status and the current language anchor. Avoid unexpected layout changes in both languages.
- Reduce initial transfers, stop idle decoration, improve touch and keyboard controls, and stream test media ranges.
- Pin Node, narrow the server checkout and add static release preparation, identity and byte verification.

See the [measurement record](progress.md) and [model limits](models/README.md). No stored-data migration or host security change is required.

## 1.0.0

Initial foreground server, CLI, recovery tools, bilingual guides, captioned tutorials and launch films.
