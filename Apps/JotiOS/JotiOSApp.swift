import JotCore
import SwiftUI
import WidgetKit

private enum IOSTab: Hashable {
    case capture
    case history
    case prompts
    case settings
}

@main
struct JotiOSApp: App {
    @UIApplicationDelegateAdaptor(JotAppDelegate.self) private var appDelegate
    @State private var model: JotAppModel
    private let watchReceiver = WatchSyncReceiver.shared
    @State private var selectedTab: IOSTab = .capture
    @Environment(\.scenePhase) private var scenePhase
    private var router = JotDeepLinkRouter.shared

    init() {
        let appModel = JotAppModel.shared
        _model = State(initialValue: appModel)
        WatchSyncReceiver.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            TabView(selection: $selectedTab) {
                NavigationStack {
                    CaptureView(model: model, isCompact: false)
                        .navigationTitle("Jot")
                }
                .tabItem {
                    Label("Capture", systemImage: "mic.fill")
                }
                .tag(IOSTab.capture)

                NavigationStack {
                    HistoryListView(model: model)
                }
                .tabItem {
                    Label("History", systemImage: "clock.arrow.circlepath")
                }
                .tag(IOSTab.history)

                NavigationStack {
                    PromptsLibraryView(model: model) { _ in
                        selectedTab = .capture
                    }
                }
                .tabItem {
                    Label("Prompts", systemImage: "sparkles")
                }
                .tag(IOSTab.prompts)

                NavigationStack {
                    SettingsView(model: model)
                }
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
                .tag(IOSTab.settings)
            }
            .preferredColorScheme(.light)
            .tint(JotTheme.accent)
            .onOpenURL { url in
                router.handle(url: url)
            }
            .onChange(of: router.pendingLink) { _, newValue in
                guard let link = newValue else { return }
                switch link {
                case .capture:
                    selectedTab = .capture
                case .history:
                    selectedTab = .history
                    _ = router.consume()
                case .settings:
                    selectedTab = .settings
                    _ = router.consume()
                }
            }
            .onAppear {
                WidgetCenter.shared.reloadAllTimelines()
                ControlCenter.shared.reloadAllControls()
                watchReceiver.syncToWatch(
                    activePrompt: nil,
                    browseablePrompts: model.browseablePrompts,
                    records: model.records,
                    hasLoadedRecords: model.hasCompletedInitialLoad || !model.records.isEmpty
                )
            }
            .onChange(of: model.browseablePrompts) { _, newPrompts in
                watchReceiver.syncToWatch(
                    activePrompt: nil,
                    browseablePrompts: newPrompts,
                    records: model.records,
                    hasLoadedRecords: model.hasCompletedInitialLoad || !model.records.isEmpty
                )
            }
            .onChange(of: model.records) { _, newRecords in
                watchReceiver.syncToWatch(
                    activePrompt: nil,
                    browseablePrompts: model.browseablePrompts,
                    records: newRecords,
                    hasLoadedRecords: model.hasCompletedInitialLoad || !newRecords.isEmpty
                )
            }
            .onChange(of: model.hasCompletedInitialLoad) { _, loaded in
                if loaded {
                    watchReceiver.syncToWatch(
                        activePrompt: nil,
                        browseablePrompts: model.browseablePrompts,
                        records: model.records,
                        hasLoadedRecords: true
                    )
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background && model.recorder.state == .idle {
                    model.clearEngagedPromptSlot()
                } else if newPhase == .active {
                    watchReceiver.syncToWatch(
                        activePrompt: nil,
                        browseablePrompts: model.browseablePrompts,
                        records: model.records,
                        hasLoadedRecords: model.hasCompletedInitialLoad || !model.records.isEmpty
                    )
                }
            }
        }
    }
}
