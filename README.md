<p align="center">
  <img src="Mimik/Assets.xcassets/AppIcon.appiconset/mimik-256.png" width="128" height="128" alt="Mimik app icon" />
</p>

<h1 align="center">Mimik</h1>

<p align="center"><strong>Open-source macOS translation workspace</strong><br/>Change once, reflect everywhere.</p>

<p align="center">
  <a href="#screenshots">Screenshots</a> ·
  <a href="#features">Features</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="#alternatives">Alternatives</a> ·
  <a href="docs/CONTRIBUTING.md">Contributing</a>
</p>

---

## About

**Mimik** is a native **macOS** app for managing app strings in one workspace and exporting to each platform’s format:

| Platform | Export |
|----------|--------|
| Android | `strings.xml` |
| iOS | `.strings` |
| Web / React | JSON |

You work in your **default language**, track progress per key, optionally **translate with local [Ollama](https://ollama.com)** (app-wide, temperature 0), and **sync via Git** when you collaborate. Data stays on your Mac—Core Data plus per-workspace files under `~/Documents/Mimik/Workspaces/`.

**Pre-beta · macOS only.** This is an early release *before* a public beta: main workflows exist, but UX, edge cases, and APIs will still move. Everything lives in this SwiftUI repo today; other platforms are not in progress.

| Stage | Status |
|-------|--------|
| **Now** | Pre-beta early release (you are here) |
| **Next** | Public beta |
| **Later** | Stable 1.0 |

**Early testers welcome:** [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md) · [Issues](https://github.com/fayaz07/mimik/issues) · [Help wanted](.github/ISSUE_TEMPLATE/help_wanted.md)

---

## Screenshots {#screenshots}

<p align="center"><em>Home — recent workspaces, create &amp; import</em></p>
<p align="center">
  <img src=".github/screenshots/beta-2026-12/01-home-recent-workspaces.png" width="88%" alt="Mimik home screen with recent workspaces" />
</p>

<p align="center"><em>Dashboard — coverage, counts, Git &amp; AI status</em></p>
<p align="center">
  <img src=".github/screenshots/beta-2026-12/02-workspace-dashboard.png" width="88%" alt="Workspace dashboard with translation stats" />
</p>

<p align="center"><em>Translations — groups, keys, and progress</em></p>
<p align="center">
  <img src=".github/screenshots/beta-2026-12/03-translations-groups.png" width="88%" alt="Translation groups and keys list" />
</p>

<p align="center"><em>Edit a key — all languages and AI Translate</em></p>
<p align="center">
  <img src=".github/screenshots/beta-2026-12/04-translations-edit-key.png" width="88%" alt="Edit translations for a single key" />
</p>

<p align="center"><em>Languages — active locales and default language</em></p>
<p align="center">
  <img src=".github/screenshots/beta-2026-12/05-languages.png" width="88%" alt="Workspace languages" />
</p>

<p align="center"><em>Per-app customization — overrides and inclusion</em></p>
<p align="center">
  <img src=".github/screenshots/beta-2026-12/09-per-app-translation-customization.png" width="88%" alt="Per-app translation overrides" />
</p>

<p align="center"><em>Version control — local Git, sync, push</em></p>
<p align="center">
  <img src=".github/screenshots/beta-2026-12/07-version-control.png" width="88%" alt="Workspace version control" />
</p>

<p align="center"><em>Translation AI — Ollama (app settings)</em></p>
<p align="center">
  <img src=".github/screenshots/beta-2026-12/08-translation-ai-settings.png" width="88%" alt="Translation AI settings with Ollama" />
</p>

<p align="center"><sub>More captures: <a href=".github/screenshots/beta-2026-12/">beta-2026-12</a></sub></p>

---

## Features {#features}

- **Workspaces** — create, import, backup (`.mimik.json`)
- **Apps** — multiple targets per workspace; platform-aware export
- **Languages** — catalog + active locales; default drives AI source
- **Translations** — nested groups, keys, completion per key
- **Per-app** — exclude keys from an app; override strings when needed
- **Export** — XML, `.strings`, JSON
- **Version control** — init repo, commit snapshots, sync from remote (ID merge), push
- **AI translate** — Ollama from **Mimik → Settings → Translation AI**; fill missing or bulk-translate groups

**Roadmap toward beta:** harden core flows, more AI providers, review/conflict UX, shared constants—not Windows yet.

---

## Alternatives {#alternatives}

| Tool | Mimik difference |
|------|------------------|
| [Lokalise](https://lokalise.com/), [Phrase](https://phrase.com/), [Crowdin](https://crowdin.com/) | No required SaaS; native Mac; Git-friendly snapshots |
| [POEditor](https://poeditor.com/), [Locize](https://locize.com/) | Offline desk app; multi-platform export in one place |
| Spreadsheets | Structure, exports, VCS, optional local AI |
| Xcode String Catalogs alone | Same workspace covers Android & web |
| [Weblate](https://weblate.org/) | Desktop UX; no server to host |

---

## Quick start {#quick-start}

```bash
git clone https://github.com/fayaz07/mimik.git
cd mimik
open Mimik.xcodeproj
```

Run the **Mimik** scheme (macOS). Requires **Xcode 16+** ([CI](.github/workflows/build.yaml)).

**Pre-beta DMG (no Xcode):** push a tag like `pre-beta-0.1.0` on `main` to publish a [GitHub Release](https://github.com/fayaz07/mimik/releases). Download the latest pre-beta build:

https://github.com/fayaz07/mimik/releases/latest/download/mimik.dmg

Optional: install [Ollama](https://ollama.com), then enable **Translation AI** in app Settings.

---

## Architecture

```
SwiftUI → Use cases → Repositories → Core Data
                    ↘ Git + exports on disk
                    ↘ Ollama (optional)
```

---

<p align="center">
  <a href="https://github.com/fayaz07/mimik/issues">Issues</a> ·
  <a href="docs/CONTRIBUTING.md">Contributing</a> ·
  <a href="https://github.com/fayaz07">@fayaz07</a>
</p>

<p align="center"><sub>Change once, reflect everywhere.</sub></p>