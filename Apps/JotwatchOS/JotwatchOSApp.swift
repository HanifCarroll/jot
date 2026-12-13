import JotCore
import SwiftUI

@main
struct JotwatchOSApp: App {
    @State private var sender = WatchSyncSender()
    @State private var autoStartRequested = false

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                WatchCaptureView(sender: sender, autoStartRequested: $autoStartRequested)
                    .navigationTitle("Jot")
            }
            .onOpenURL { url in
                guard case .capture(let mode, let autoStart) = JotDeepLink(url: url),
                      mode == .voice else {
                    return
                }
                if autoStart {
                    autoStartRequested = true
                }
            }
        }
    }
}
