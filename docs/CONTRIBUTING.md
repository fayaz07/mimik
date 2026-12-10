# Contributing to Mimik

Mimik is **open source** and in a **pre-beta early release**—before a public beta, but real enough to dogfood. Developers, translators, and designers who want a local-first alternative to cloud CMS tools are welcome to try it and report what breaks.

## Ways to help

| Area | Examples |
|------|-----------|
| **macOS app** | SwiftUI, Core Data, export formats, Git sync UX |
| **Translation AI** | Ollama prompts, new providers (OpenAI-compatible APIs), batch performance |
| **Docs & marketing** | README, shot lists, demo videos, comparison with alternatives |
| **QA** | Repro steps, edge cases (many languages, large workspaces, merge conflicts) |
| **Future ideas** | Windows/Linux clients, more export formats (likely after beta)—nothing started yet |

Not sure where to start? Open a **[help wanted](https://github.com/fayaz07/mimik/issues/new?template=help_wanted.md)** issue or say hi in your PR description.

## Dev setup

1. **Requirements:** macOS, Xcode 16+ (see CI), Git.
2. Clone and open `Mimik.xcodeproj`.
3. Build & run the **Mimik** scheme.
4. Optional: [Ollama](https://ollama.com) for local AI translate (`Mimik → Settings → Translation AI`).

```bash
git clone https://github.com/fayaz07/mimik.git
cd mimik
open Mimik.xcodeproj
```

## Project layout (high level)

- `Mimik/Features/` — SwiftUI screens
- `Mimik/Data/` — use cases, repositories, Core Data, export/VCS/AI
- `Mimik/DI/` — Factory dependency injection
- `scripts/` — marketing capture helpers

Architecture notes: [.qwen/architecture/README.md](../.qwen/architecture/README.md) (internal doc, may evolve).

## Pull requests

1. Fork → branch from `main`.
2. Keep changes focused; match existing patterns (use cases, `ViewState`, Factory DI).
3. Fill out the [PR template](../.github/PULL_REQUEST_TEMPLATE.md).
4. Ensure **`xcodebuild -scheme Mimik -destination 'platform=macOS' build`** succeeds.

## Reporting bugs

Use the [bug report template](../.github/ISSUE_TEMPLATE/bug_report.md). Include macOS version, steps, and screenshots if UI-related.

## Code of conduct

Be direct, kind, and constructive. We’re building tools for teams who ship apps in many languages—diverse perspectives matter.

## License

Confirm license with maintainers before assuming redistribution terms; early builds are distributed from this repository and CI artifacts.