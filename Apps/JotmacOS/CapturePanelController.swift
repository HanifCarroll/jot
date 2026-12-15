import AppKit
import JotCore
import SwiftUI

@MainActor
final class CapturePanelController {
    private var panel: NSPanel?
    private let model: JotAppModel

    init(model: JotAppModel) {
        self.model = model
    }

    func toggle() {
        if let panel, panel.isVisible, panel.isKeyWindow {
            if model.recorder.state == .idle {
                panel.orderOut(nil)
            } else {
                show()
            }
        } else {
            show()
        }
    }

    func triggerHotkey() {
        if let panel, panel.isVisible {
            if panel.isKeyWindow && NSApp.isActive {
                if model.recorder.state == .idle {
                    panel.orderOut(nil)
                } else {
                    show()
                }
                return
            }
            if model.recorder.state != .idle {
                show()
                return
            }
        }

        if model.recorder.state == .idle {
            model.clearEngagedPromptSlot()
            JotDeepLinkRouter.shared.open(.capture(mode: .voice, autoStart: false))
        }
        show()

        if model.recorder.state == .idle {
            let captureModel = model
            Task { @MainActor in
                guard captureModel.recorder.state == .idle else { return }
                do {
                    try await captureModel.startVoiceRecording()
                } catch {
                    captureModel.errorMessage = error.localizedDescription
                }
            }
        }
    }

    func show() {
        if panel == nil {
            createPanel()
        }
        guard let panel else { return }

        if !panel.isVisible {
            let mouseLocation = NSEvent.mouseLocation
            let activeScreen =
                NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) })
                ?? NSScreen.main
                ?? NSScreen.screens.first

            if let screen = activeScreen {
                let frame = screen.visibleFrame
                let panelSize = panel.frame.size
                let x = frame.midX - panelSize.width / 2
                let y = frame.maxY - panelSize.height - 96
                panel.setFrameOrigin(NSPoint(x: x, y: y))
            }
        }

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    private func createPanel() {
        let rootView = CaptureView(model: model, isCompact: true)
            .preferredColorScheme(.light)
            .tint(JotTheme.accent)
        let hostingView = NSHostingView(rootView: rootView)
        let newPanel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 420),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        newPanel.title = "Quick Jot"
        newPanel.titleVisibility = .hidden
        newPanel.titlebarAppearsTransparent = true
        newPanel.appearance = NSAppearance(named: .aqua)
        newPanel.backgroundColor = NSColor(red: 0.949, green: 0.949, blue: 0.969, alpha: 1.0)
        newPanel.isFloatingPanel = false
        newPanel.level = .normal
        newPanel.collectionBehavior = [.moveToActiveSpace]
        newPanel.isMovableByWindowBackground = true
        newPanel.hidesOnDeactivate = false
        newPanel.contentView = hostingView
        self.panel = newPanel
    }
}
