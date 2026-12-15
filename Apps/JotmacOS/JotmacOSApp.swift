import AppKit
import SwiftUI

@main
struct JotmacOSApp: App {
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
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
                .background(MainWindowAccessor())
        }
        .defaultSize(width: 780, height: 560)
        .defaultPosition(.center)
    }
}

@MainActor
private final class MacAppDelegate: NSObject, NSApplicationDelegate {
    private var sigtermSource: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler {
            Task { @MainActor in
                NSApp.terminate(nil)
            }
        }
        source.resume()
        sigtermSource = source
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let model = JotAppModel.shared
        guard model.recorder.state != .idle else {
            return .terminateNow
        }

        Task { @MainActor in
            let prompt = model.selectedLibraryPrompt ?? model.engagedPromptSlot?.prompt
            let slotID = model.selectedLibraryPrompt == nil ? model.engagedPromptSlot?.id : nil
            await model.stopAndSaveVoiceCaptureAsync(prompt: prompt, slotID: slotID)
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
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
            NSApp.setActivationPolicy(.regular)
            openWindow(id: "main")
            MainWindowLifecycleCoordinator.shared.windowDidRequestOpen()
        }
    }
}

private struct MainWindowAccessor: NSViewRepresentable {
    func makeNSView(context: Context) -> MainWindowObservingView {
        MainWindowObservingView()
    }

    func updateNSView(_ nsView: MainWindowObservingView, context: Context) {}
}

private final class MainWindowObservingView: NSView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window {
            MainWindowLifecycleCoordinator.shared.attach(to: window)
        }
    }
}

@MainActor
private final class MainWindowLifecycleCoordinator {
    static let shared = MainWindowLifecycleCoordinator()

    private weak var trackedWindow: NSWindow?
    private var closeObserver: NSObjectProtocol?
    private var isSessionOpen = false

    func attach(to window: NSWindow) {
        if trackedWindow !== window {
            if let closeObserver {
                NotificationCenter.default.removeObserver(closeObserver)
                self.closeObserver = nil
            }
            trackedWindow = window
            window.isRestorable = false
            window.setFrameAutosaveName("")
            closeObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification,
                object: window,
                queue: .main
            ) { _ in
                Task { @MainActor in
                    MainWindowLifecycleCoordinator.shared.handleWindowWillClose()
                }
            }
        }
        handleWindowOpened(window)
    }

    func windowDidRequestOpen() {
        if let window = trackedWindow {
            handleWindowOpened(window)
        }
    }

    func handleWindowOpened(_ window: NSWindow) {
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        let shouldCenter = !isSessionOpen
        isSessionOpen = true
        if shouldCenter {
            Self.centerOnActiveScreen(window)
        }
        DispatchQueue.main.async {
            Task { @MainActor in
                MainWindowLifecycleCoordinator.shared.completeWindowOpen(shouldCenter: shouldCenter)
            }
        }
    }

    private func completeWindowOpen(shouldCenter: Bool) {
        guard let window = trackedWindow else { return }
        if shouldCenter {
            Self.centerOnActiveScreen(window)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func handleWindowWillClose() {
        isSessionOpen = false
        DispatchQueue.main.async {
            Task { @MainActor in
                MainWindowLifecycleCoordinator.shared.finishWindowWillClose()
            }
        }
    }

    private func finishWindowWillClose() {
        guard !isSessionOpen, !(trackedWindow?.isVisible ?? false) else { return }
        if NSApp.activationPolicy() != .accessory {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    private static func centerOnActiveScreen(_ window: NSWindow) {
        let mouseLocation = NSEvent.mouseLocation
        let targetScreen =
            NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) })
            ?? NSScreen.main
            ?? window.screen
            ?? NSScreen.screens.first

        guard let screen = targetScreen else {
            window.center()
            return
        }

        let visibleFrame = screen.visibleFrame
        let size = window.frame.size
        let origin = NSPoint(
            x: (visibleFrame.midX - size.width / 2).rounded(),
            y: (visibleFrame.midY - size.height / 2).rounded()
        )
        window.setFrameOrigin(origin)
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
