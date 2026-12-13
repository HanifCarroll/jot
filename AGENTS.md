# Repository Conventions

## Source of Truth

- `project.yml` is the source of truth for Xcode targets and build settings. Run `make generate` after adding or removing app source files or changing target settings.
- Shared domain logic belongs in `Packages/JotCore`, covered by unit tests in `Packages/JotCore/Tests/JotCoreTests`.

## Code Standards

- Swift 6.0 with `SWIFT_STRICT_CONCURRENCY = complete`.
- Zero third-party Swift package dependencies. Use Apple system frameworks only (`Foundation`, `SwiftUI`, `AVFoundation`, `Carbon` on macOS).
- Keep all capture, prompt, and storage logic decoupled from any specific external note app, task manager, or server API.

## Verification

Run these checks before considering any change complete:

```bash
make test
make build-macos
make build-ios
```

## Public Repository Hygiene

This repository is public. Never commit personal filesystem paths, Apple Developer Team IDs, bundle identifiers tied to personal domains, credentials, or private workflow references. Put machine-local signing configuration in `Config/Local.xcconfig`, which is gitignored.
