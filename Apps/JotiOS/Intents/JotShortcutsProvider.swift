import AppIntents
import JotCore

struct JotiOSIntentsPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] {
        [JotCoreIntentsPackage.self]
    }
}

public struct JotShortcutsProvider: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RecordVoiceJotIntent(),
            phrases: [
                "Record a voice note in \(.applicationName)",
                "Start a voice journal in \(.applicationName)"
            ],
            shortTitle: "Record Voice Jot",
            systemImageName: "mic.fill"
        )
        AppShortcut(
            intent: CaptureTextJotIntent(),
            phrases: [
                "Write a note in \(.applicationName)",
                "Write a journal entry in \(.applicationName)"
            ],
            shortTitle: "Write Text Jot",
            systemImageName: "text.alignleft"
        )
    }
}
