import SwiftUI

@main
struct JotiOSApp: App {
    @State private var model = JotAppModel()

    var body: some Scene {
        WindowGroup {
            TabView {
                NavigationStack {
                    CaptureView(model: model, isCompact: false)
                        .navigationTitle("Jot")
                        .navigationBarTitleDisplayMode(.inline)
                }
                .tabItem {
                    Label("Capture", systemImage: "mic.fill")
                }

                NavigationStack {
                    HistoryListView(model: model)
                }
                .tabItem {
                    Label("History", systemImage: "clock.arrow.circlepath")
                }

                NavigationStack {
                    SettingsView(model: model)
                }
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
            }
        }
    }
}
