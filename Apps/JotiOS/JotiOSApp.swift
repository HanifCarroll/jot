import JotCore
import SwiftUI
import WidgetKit

private enum IOSTab: Hashable {
    case capture
    case history
    case settings
}

@main
struct JotiOSApp: App {
    @State private var model: JotAppModel
    @State private var watchReceiver: WatchSyncReceiver
    @State private var selectedTab: IOSTab = .capture
    @Environment(\.scenePhase) private var scenePhase
    private var router = JotDeepLinkRouter.shared

    init() {
        let appModel = JotAppModel.shared
        _model = State(initialValue: appModel)
        _watchReceiver = State(initialValue: WatchSyncReceiver(model: appModel))
    }

    var body: some Scene {
        WindowGroup {
            TabView(selection: $selectedTab) {
                NavigationStack {
                    CaptureView(model: model, isCompact: false)
                        .navigationTitle("Jot")
                        .navigationBarTitleDisplayMode(.inline)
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
                    SettingsView(model: model)
                }
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
                .tag(IOSTab.settings)
            }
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
                watchReceiver.syncPromptsToWatch(
                    activePrompt: nil,
                    browseablePrompts: model.browseablePrompts
                )
            }
            .onChange(of: model.browseablePrompts) { _, newPrompts in
                watchReceiver.syncPromptsToWatch(
                    activePrompt: nil,
                    browseablePrompts: newPrompts
                )
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background && model.recorder.state == .idle {
                    model.clearEngagedPromptSlot()
                }
            }
        }
    }
}
