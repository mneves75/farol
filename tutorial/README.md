# Follow a Farol job from request to receipt

Each edition has its own voice track, synchronized captions, chapter markers and written commands. Open a chapter in the player or download its MP4 and matching WebVTT file.

| Language | Chapters and transcript | Video | Captions | Short film |
| --- | --- | --- | --- | --- |
| Português do Brasil | [Abrir o tutorial](https://mneves75.github.io/farol/#tutorial) | [MP4](https://mneves75.github.io/farol/farol-pt.mp4) | [VTT](../site/media/farol-pt.vtt) | [20 s](https://mneves75.github.io/farol/launch-pt.mp4) |
| US English | [Open the tutorial](https://mneves75.github.io/farol/en/#tutorial) | [MP4](https://mneves75.github.io/farol/farol-en.mp4) | [VTT](../site/media/farol-en.vtt) | [20 s](https://mneves75.github.io/farol/launch-en.mp4) |

## Practice safely

Start with a standard macOS account and a fresh checkout under a short path. Run only commands you have reviewed. Never paste a sample identifier, digest or approval from an illustration into an installed service. The terminal sequences are animated examples. Your machine supplies the actual identifiers and receipts.

- **Chapters 1–4** cover the source build, local demonstration and host inventory. A negative inventory result is a valid reason to stop before installation.
- **Chapters 5–9** start the foreground services, inspect their state, submit a job and recover the same result after reconnecting.
- **Chapters 10–14** review a Swift example before approval and compare the delivered result with the expected tests. Repeat the check with one test name missing. The verifier must reject the mismatch even though the server still reports success.
- **Chapters 15–16** walk through a recovery rehearsal and the remaining checks before installing on a dedicated machine. Review the [deployment guide](../docs/DEPLOY.md) and [drills](../DRILLS.md) before planning system changes.

## Editing the lessons

[lessons.json](lessons.json) contains the original narration, terminal lines and tips. The site reads the transcript from that file and the chapter starts in seconds from [timing.json](../site/media/timing.json). When re-recording a chapter, update its language's captions, MP4 bookmarks and timeline together. Keep the chapter IDs stable and the first start at zero. The [site checks](../site/README.md) exercise seeking and caption loading.

The tutorials use locally synthesized voices. The separate launch films use an original instrumental score and the twelve check names from the [native canary](../Sources/Farol/Runner.swift). The public files contain the finished media and Farol teaching material. No external membership or model download is required to watch them or build the site.
