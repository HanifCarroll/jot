# Jot

Jot is a native SwiftUI voice and text journaling app for macOS, iOS, and watchOS. It is built for fast, low-friction capture—both unprompted thoughts and responses to random prompts—synced through your own private iCloud Drive container using an open, file-based data contract.

> **Open Source, Closed to Contributions**
>
> Jot is open source under the [MIT License](LICENSE) so you can inspect the code, run it yourself, or fork it for your own setup. This repository is closed to external pull requests, issues, and feature requests. See [CONTRIBUTING.md](CONTRIBUTING.md) for details.

## Why Jot

Most journaling apps lock your recordings and entries inside proprietary databases. Jot keeps the app simple and decouples capture from downstream workflows:

- **Fast capture on every Apple device:** A menu bar panel with a global hotkey (`⌘⇧J`) on macOS, a voice-first app on iPhone with Lock Screen widgets and Control Center / Action Button shortcuts, and standalone offline Apple Watch capture with Watch complications.
- **Capture-first with lightweight history:** Browse recent captures, replay original audio, and see live import status (`Pending`, `Importing`, `Imported`, or `Failed`), while long-term reading and editing stay in your own notes system.
- **Pluggable prompt engine and random notifications:** Supports an external prompt queue (`prompts/queue.json`) with automatic fallback to a curated offline bank in English and Spanish, custom user prompts, and synced local notifications with Record, Snooze, Shuffle, and Dismiss actions.
- **Open file contract over private iCloud Drive:** Captures write locally first as standard JSON metadata and AAC `.m4a` audio, so any script or automation you run on your Mac can transcribe, import, and write status sidecars back without a custom backend server.

## Repository Layout

```text
jot/
├── Packages/
│   └── JotCore/              # Shared Swift 6 package (models, storage, prompts, audio)
├── Apps/
│   ├── Shared/               # Shared SwiftUI views, deep-link router, and app model
│   ├── JotmacOS/             # macOS menu bar app, global hotkey panel, and main window
│   ├── JotiOS/               # iOS voice-first app, AppIntents, and Watch sync receiver
│   ├── JotiOSWidgets/        # Lock Screen widgets and Control Center / Action Button controls
│   ├── JotwatchOS/           # Standalone Apple Watch recorder and WatchConnectivity queue
│   └── JotwatchWidgets/      # Apple Watch complications
├── Config/
│   ├── Base.xcconfig         # Shared Xcode build settings (no personal Team IDs)
│   └── Local.xcconfig.example
├── docs/
│   ├── SPEC.md               # Product specification and implementation phases
│   └── DATA-CONTRACT.md      # JSON schemas and iCloud Drive directory layout
├── ARCHITECTURE.md           # Codebase architecture and module boundaries
├── AGENTS.md                 # Build commands and repo conventions
├── CONTRIBUTING.md           # Contribution policy
├── Makefile                  # Shortcuts for XcodeGen, tests, and builds
└── project.yml               # XcodeGen project definition
```

## Quickstart

### Requirements

- macOS 15+ and Xcode 16+ (Swift 6)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- An Apple Developer account (required for iCloud Drive containers and device installs)

### Setup

1. Clone the repository and copy the local build configuration template:

   ```bash
   git clone https://github.com/HanifCarroll/jot.git
   cd jot
   cp Config/Local.xcconfig.example Config/Local.xcconfig
   ```

2. Edit `Config/Local.xcconfig` with your Apple Developer Team ID and a unique bundle identifier prefix:

   ```xcconfig
   DEVELOPMENT_TEAM = YOUR_TEAM_ID
   JOT_BUNDLE_ID_PREFIX = com.yourname.jot
   ```

3. Generate `Jot.xcodeproj` and run the test suite:

   ```bash
   make generate
   make test
   ```

4. Build the macOS, iOS, and watchOS apps (or open `Jot.xcodeproj` in Xcode to run on your devices):

   ```bash
   make build-macos
   make build-ios
   make build-watchos
   ```

## Data Contract

Jot stores all captures, status sidecars, and prompt files in its private iCloud Drive ubiquity container (`iCloud.$(JOT_BUNDLE_ID_PREFIX)`), falling back automatically to Application Support when iCloud is unavailable.

- `captures/<uuid>.json` and `captures/<uuid>.m4a` store each entry.
- `status/<uuid>.json` lets external importers report progress, resolved titles, and errors back to the app.
- `prompts/queue.json` and `prompts/schedule.json` drive external prompts and cross-device notification timing.

Read [docs/DATA-CONTRACT.md](docs/DATA-CONTRACT.md) for full schemas and atomicity rules, or [ARCHITECTURE.md](ARCHITECTURE.md) to explore the codebase.
