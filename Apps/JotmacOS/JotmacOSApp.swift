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
                .frame(minWidth: 700, minHeight: 500)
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
    case prompts = "Prompts"
    case settings = "Settings"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .capture: return "mic.fill"
        case .history: return "clock.arrow.circlepath"
        case .prompts: return "sparkles"
        case .settings: return "gearshape"
        }
    }
}

private struct MacMainWindowView: View {
    @Bindable var model: JotAppModel
    @State private var selection: MacSidebarTab = .capture

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: "waveform")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(JotTheme.accent, in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                    Text("Jot")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(JotTheme.textPrimary)

                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.top, 14)
                .padding(.bottom, 10)

                ForEach(MacSidebarTab.allCases) { tab in
                    let isSelected = selection == tab
                    Button {
                        selection = tab
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: tab.systemImage)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(isSelected ? JotTheme.accent : JotTheme.textSecondary)
                                .frame(width: 16)

                            Text(tab.rawValue)
                                .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? JotTheme.textPrimary : JotTheme.textSecondary)

                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7.5)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(JotTheme.surfaceSelected)
                                    .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Spacer()
            }
            .padding(.horizontal, 10)
            .frame(width: 190)
            .background(JotTheme.surfaceSidebar)

            Rectangle()
                .fill(JotTheme.border)
                .frame(width: 0.5)

            Group {
                switch selection {
                case .capture:
                    CaptureView(model: model, isCompact: false)
                case .history:
                    NavigationStack {
                        HistoryListView(model: model)
                    }
                case .prompts:
                    NavigationStack {
                        PromptsLibraryView(model: model) { _ in
                            selection = .capture
                        }
                    }
                case .settings:
                    SettingsView(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(JotTheme.canvas)
        }
        .preferredColorScheme(.light)
        .tint(JotTheme.accent)
    }
}
