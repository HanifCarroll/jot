# Jot Data Contract

Jot stores all shared files inside its private iCloud Drive ubiquity container (`Documents/`), or under Application Support when iCloud is unavailable. External scripts and importers integrate with Jot exclusively through this directory structure.

## Directory Layout

```text
ContainerRoot/
├── captures/
│   ├── <uuid>.m4a       # Permanent AAC audio file for voice captures
│   └── <uuid>.json      # Capture metadata and text payload
├── status/
│   └── <uuid>.json      # Processing status written by an external importer
└── prompts/
    ├── queue.json       # Optional externally generated prompt batch
    ├── custom.json      # User-created prompts saved in-app
    └── schedule.json    # Shared daily prompt schedule and state
```

## Atomic Write Guarantees

1. For voice captures, Jot writes `<uuid>.m4a` completely before writing `<uuid>.json` atomically. An external watcher observing `<uuid>.json` can rely on the matching audio file already existing.
2. External writers updating `status/<uuid>.json`, `prompts/queue.json`, or `prompts/schedule.json` should write to a temporary file and rename atomically into place.

## `captures/<uuid>.json`

Voice capture example:

```json
{
  "id": "550e8400-e29b-41d4-a716-446655440000",
  "kind": "voice",
  "created_at": "2026-12-13T14:22:10-05:00",
  "timezone": "America/New_York",
  "device": "iPhone",
  "prompt_id": "prompt-2026-12-13-02",
  "prompt_text": "What gave you the most energy this morning?",
  "prompt_language": "en",
  "audio_filename": "550e8400-e29b-41d4-a716-446655440000.m4a",
  "duration_seconds": 184.6,
  "text_body": null
}
```

- `created_at`: ISO-8601 timestamp formatted with the capture's local UTC offset.
- `kind`: `"voice"` or `"text"`.
- For text captures, `text_body` contains the literal text while `audio_filename` and `duration_seconds` are `null`.
- For unprompted captures, `prompt_id`, `prompt_text`, and `prompt_language` are `null`.

## `status/<uuid>.json`

Written by an external importer so Jot's history list reflects processing progress:

```json
{
  "id": "550e8400-e29b-41d4-a716-446655440000",
  "state": "imported",
  "imported_at": "2026-12-13T14:24:05-03:00",
  "vault_path": "journal/2026/12/2026-12-13 - Morning Walk and Energy.md",
  "title": "Morning Walk and Energy",
  "things_tasks_added": 1,
  "needs_audio_check_count": 0,
  "error": null
}
```

- When no status file exists for a capture, Jot treats its state as `"pending"`.
- Valid external `state` values are `"importing"`, `"imported"`, and `"failed"`.
- When the user taps Retry on a failed capture in Jot, the app deletes `status/<uuid>.json` so the external watcher can pick up the capture again idempotently.

## `prompts/queue.json`

```json
{
  "updated_at": "2026-12-13T08:00:00Z",
  "prompts": [
    {
      "id": "ext-2026-12-13-01",
      "text": "What small thing felt unexpectedly good today?",
      "language": "en",
      "category": "reflection",
      "generated_at": "2026-12-13T08:00:00Z",
      "source": "external"
    }
  ]
}
```

- `language`: `"en"` or `"es"`.
- `source`: `"external"`, `"curated"`, or `"custom"`.

## `prompts/schedule.json`

```json
{
  "day_key": "2026-12-13",
  "updated_at": "2026-12-13T09:00:00-03:00",
  "slots": [
    {
      "id": "slot-01",
      "prompt": {
        "id": "ext-2026-12-13-01",
        "text": "What small thing felt unexpectedly good today?",
        "language": "en",
        "category": "reflection",
        "generated_at": "2026-12-13T08:00:00Z",
        "source": "external"
      },
      "scheduled_at": "2026-12-13T11:15:00-03:00",
      "snoozed_until": null,
      "answered_at": null,
      "dismissed_at": null
    }
  ]
}
```
