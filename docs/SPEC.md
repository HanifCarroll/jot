# Jot Specification

## 1. Overview

Jot is a native SwiftUI voice and text journal for macOS, iOS, and watchOS. It captures both unprompted thoughts and responses to random daily prompts, saving them offline-first into a private iCloud Drive container using an open file contract.

Jot keeps the app focused on capture, lightweight recent history, inline audio playback, and prompt notifications. Long-term reading, transcription, vault organization, and task extraction belong to optional external automations that read and write the container's files.

## 2. Device Experience

- **macOS:** Menu bar app with a configurable global hotkey (`⌘⇧J`) that opens a compact floating capture panel, alongside an optional main window for recent history, playback, and settings.
- **iOS:** Opens voice-first with a one-tap switch to text, background and lock-screen recording, pause/resume controls, Lock Screen and Home Screen widgets, and Control Center / Action Button `AppIntents`.
- **watchOS:** Standalone offline voice capture via `WatchConnectivity`, Watch complications, and synced active prompt display.

## 3. Prompt System

- **Pluggable prompt sources:** Supports an external prompt feed (`prompts/queue.json`) as well as a built-in curated bank (English and Spanish) and custom user prompts. When the external feed is empty or disabled, Jot falls back automatically to the curated and custom bank.
- **Random pacing without backlog guilt:** Sends a configurable number of prompts per day within an active window with a minimum gap between notifications. An unanswered prompt stays visible as the current prompt until the next scheduled prompt replaces it or the day ends.
- **Cross-device sync:** Shares daily schedules and answered/dismissed state through `prompts/schedule.json`, with a per-device mute toggle for focus time.

## 4. Implementation Phases

1. **Phase 1 — Core Capture and macOS/iOS Apps (Complete):** `JotCore` package, iCloud Drive container sync, macOS menu bar and global hotkey panel, iOS voice-first capture UI, recent history with playback and status badges, and unit tests.
2. **Phase 2 — Apple Watch and System Entry Points (Complete):** watchOS standalone voice recorder, Watch complication, `WatchConnectivity` file sync, iOS Lock Screen and Home Screen widgets, and Control Center / Action Button `AppIntents`.
3. **Phase 3 — Local Notifications and Cross-Device Prompt Sync (Complete):** Local user notifications scheduled from `prompts/schedule.json`, interactive notification actions (`Record Voice`, `Write Text`, `Snooze 30m`, `Shuffle`, `Dismiss`), cross-device delivered-notification clearing, and in-app schedule preview.
