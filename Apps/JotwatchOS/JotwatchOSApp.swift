import JotCore
import SwiftUI
import WatchKit

@MainActor
final class JotWatchAppDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        WatchSyncSender.shared.activate()
        WatchSyncSender.shared.scheduleBackgroundRefreshIfNeeded()
    }

    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        for task in backgroundTasks {
            if let connectivityTask = task as? WKWatchConnectivityRefreshBackgroundTask {
                WatchSyncSender.shared.handleWatchConnectivityBackgroundTask(connectivityTask)
            } else if let refreshTask = task as? WKApplicationRefreshBackgroundTask {
                Task { @MainActor in
                    await WatchSyncSender.shared.handleBackgroundRefresh()
                    refreshTask.setTaskCompletedWithSnapshot(false)
                }
            } else {
                task.setTaskCompletedWithSnapshot(false)
            }
        }
    }
}

@main
struct JotwatchOSApp: App {
    @WKApplicationDelegateAdaptor(JotWatchAppDelegate.self) private var appDelegate
    @State private var sender = WatchSyncSender.shared
    @State private var selectedTab: Int = 0
    @State private var selectedPrompt: PromptItem?
    @State private var autoStartRequested = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            TabView(selection: $selectedTab) {
                NavigationStack {
                    WatchCaptureView(
                        sender: sender,
                        autoStartRequested: $autoStartRequested,
                        selectedPrompt: $selectedPrompt,
                        onOpenHistory: { selectedTab = 1 },
                        onOpenPrompts: { selectedTab = 2 }
                    )
                    .navigationTitle("Jot")
                }
                .tag(0)

                NavigationStack {
                    WatchHistoryView(sender: sender)
                }
                .tag(1)

                NavigationStack {
                    WatchPromptsView(
                        sender: sender,
                        activePromptID: selectedPrompt?.id ?? sender.syncedPrompt?.id
                    ) { prompt in
                        selectedPrompt = prompt
                        selectedTab = 0
                    }
                }
                .tag(2)
            }
            .onOpenURL { url in
                guard case .capture(let mode, let autoStart) = JotDeepLink(url: url),
                      mode == .voice else {
                    return
                }
                selectedTab = 0
                if autoStart {
                    autoStartRequested = true
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    sender.flushPendingTransfers(wakeCompanion: true)
                    sender.requestHistorySyncFromPhone()
                }
            }
        }
    }
}
