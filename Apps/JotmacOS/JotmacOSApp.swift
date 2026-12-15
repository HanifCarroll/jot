import AppKit
import SwiftUI

@main
struct JotmacOSApp: App {
    @State private var coordinator = MacAppCoordinator()

    var body: some Scene {
        MenuBarExtra("Jot", systemImage: "waveform.circle.fill") {
            Button("Quick Capture (⌘⇧J)") {
                coordinator.panelController.toggle()
            }
            Divider()
            MenuBarWindowButton()
            Divider()
            Button("Quit Jot") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }

        Window("Jot", id: "main") {
            MacMainWindowView(model: coordinator.model)
                .frame(minWidth: 680, minHeight: 480)
        }
    }
}

@MainActor
@Observable
private final class MacAppCoordinator {
    let model: JotAppModel
    let panelController: CapturePanelController

    init() {
        let appModel = JotAppModel.shared
        self.model = appModel
        let controller = CapturePanelController(model: appModel)
        self.panelController = controller

        appModel.onOpenCaptureRequested = { _ in
            controller.show()
        }

        GlobalHotkeyManager.shared.onTrigger = {
            controller.triggerHotkey()
        }
        GlobalHotkeyManager.shared.registerDefaultHotKey()
    }
}

private struct MenuBarWindowButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Open Jot Window") {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "main")
        }
    }
}

private enum MacSidebarTab: String, CaseIterable, Identifiable {
    case capture = "Capture"
    case history = "History"
    case settings = "Settings"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .capture: return "mic.fill"
        case .history: return "clock.arrow.circlepath"
        case .settings: return "gearshape"
        }
    }
}

private struct MacMainWindowView: View {
    @Bindable var model: JotAppModel
    @State private var selection: MacSidebarTab? = .capture

    var body: some View {
        NavigationSplitView {
            List(MacSidebarTab.allCases, selection: $selection) { tab in
                Label(tab.rawValue, systemImage: tab.systemImage)
                    .tag(tab)
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 185)
        } detail: {
            switch selection ?? .capture {
            case .capture:
                CaptureView(model: model, isCompact: false)
            case .history:
                NavigationStack {
                    HistoryListView(model: model)
                }
            case .settings:
                SettingsView(model: model)
            }
        }
    }
}
