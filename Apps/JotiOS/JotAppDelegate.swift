import JotCore
import UIKit

final class JotAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        MainActor.assumeIsolated {
            _ = JotAppModel.shared
        }
        WatchSyncReceiver.shared.activate()
        return true
    }

    func applicationWillTerminate(_ application: UIApplication) {
        MainActor.assumeIsolated {
            JotBackgroundRecordingController.shared.recorder.flushForTermination()
        }
    }
}
