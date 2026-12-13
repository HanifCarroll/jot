# Architecture

Jot separates capture and prompt delivery from downstream transcription, note storage, and task extraction. The SwiftUI apps never embed note-vault paths, personal automation logic, or LLM API keys.

## High-Level Components

1. **Jot Client Apps (`Apps/JotmacOS`, `Apps/JotiOS`, and shared UI in `Apps/Shared`):**
   Provide offline-first voice and text capture, inline audio playback, recent capture history, and prompt controls.
2. **`JotCore` Swift Package (`Packages/JotCore`):**
   Contains all domain models, atomic file storage, iCloud Drive container discovery, prompt selection and scheduling, and `AVFoundation` audio recording/playback.
3. **External Consumers and Prompt Producers (outside this repo):**
   Watch the iCloud Drive container's `captures/` folder to transcribe audio, file entries into your notes system, write back `status/<uuid>.json`, and refresh `prompts/queue.json`.

## `JotCore` Module Layout

- `Models/`: `Codable`, `Sendable` types for `Capture`, `ImportStatus`, `CaptureRecord`, `PromptItem`, `PromptSchedule`, and `JotSettings`.
- `Storage/`:
  - `ContainerLocator`: Resolves the private iCloud Drive ubiquity container (`Documents/`) and falls back cleanly to Application Support when iCloud is unavailable or unsigned.
  - `CaptureStore`: Persists audio files before metadata JSON so watchers never observe a half-written capture.
  - `StatusStore`: Reads external `status/<uuid>.json` sidecars and clears failed sidecars on user retry.
  - `PromptStore`: Reads and writes `prompts/queue.json`, `prompts/custom.json`, and `prompts/schedule.json`.
- `Prompts/`:
  - `CuratedPromptBank`: Built-in categorized English and Spanish prompts.
  - `PromptProvider`: Selects prompts from the external queue first (when enabled) and falls back automatically to curated and custom prompts.
  - `PromptScheduler`: Generates randomized daily slots within the configured active window while enforcing minimum spacing and no backlog accumulation.
  - `PromptNotificationPlan`: Pure scheduler output builder translating unresolved future/snoozed slots into deterministic local notification plans and identifying resolved slots to clear across devices.
- `Apps/Shared/PromptNotificationManager.swift`: Manages `UNUserNotificationCenter` permissions, interactive actions (`Record Voice`, `Write Text`, `Snooze 30m`, `Shuffle`, `Dismiss`), and cross-device notification cleanup.
- `Audio/`:
  - `AudioRecorder`: Streams AAC `.m4a` audio to disk continuously with pause/resume and normalized metering.
  - `AudioPlayer`: Plays back saved voice captures inline.

## Platform Targets

- **`JotmacOS`**: Menu bar extra with a global `⌘⇧J` Carbon hotkey that toggles a floating non-activating capture panel, plus a full window for recent history, playback, and settings.
- **`JotiOS`**: Voice-first capture tab, recent history with playback and import status badges, prompt/storage settings, `AppIntents` (`RecordVoiceJotIntent`, `CaptureTextJotIntent`), and a `WatchConnectivity` receiver that imports transferred Apple Watch recordings into `CaptureStore`.
- **`JotiOSWidgets`**: Lock Screen and Home Screen widgets (`JotLockScreenWidget`) plus iOS 18 `ControlWidget` buttons (`JotVoiceControlWidget`, `JotTextControlWidget`) for Control Center, Lock Screen controls, and the Action Button.
- **`JotwatchOS` & `JotwatchWidgets`**: Standalone offline voice recorder backed by `WatchPendingQueue` and `WCSession.transferFile`, paired with Watch face complications that launch voice recording directly.
