import Foundation
import JotCore
import UserNotifications

@MainActor
final class PromptNotificationManager: NSObject, UNUserNotificationCenterDelegate {
    var onOpenCapture: ((CaptureKind, String?) -> Void)?
    var onSnooze: ((String, Int) -> Void)?
    var onShuffle: ((String) -> Void)?
    var onDismiss: ((String) -> Void)?

    private var lastSyncedSignature: String?

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
        configureCategories()
    }

    func configureCategories() {
        var actions: [UNNotificationAction] = [
            UNNotificationAction(
                identifier: PromptNotificationIdentifiers.recordVoiceActionID,
                title: "Record Voice",
                options: [.foreground]
            )
        ]

        #if !os(watchOS)
        actions.append(
            UNNotificationAction(
                identifier: PromptNotificationIdentifiers.writeTextActionID,
                title: "Write Text",
                options: [.foreground]
            )
        )
        #endif

        actions.append(contentsOf: [
            UNNotificationAction(
                identifier: PromptNotificationIdentifiers.snoozeActionID,
                title: "Snooze 30m",
                options: []
            ),
            UNNotificationAction(
                identifier: PromptNotificationIdentifiers.shuffleActionID,
                title: "Shuffle",
                options: []
            ),
            UNNotificationAction(
                identifier: PromptNotificationIdentifiers.dismissActionID,
                title: "Dismiss",
                options: [.destructive]
            )
        ])

        let category = UNNotificationCategory(
            identifier: PromptNotificationIdentifiers.categoryID,
            actions: actions,
            intentIdentifiers: [],
            options: []
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            return false
        }
    }

    func syncNotifications(schedule: PromptSchedule?, settings: JotSettings, force: Bool = false) async {
        let plan = PromptNotificationPlan.build(schedule: schedule, settings: settings)
        let resolvedIDs = PromptNotificationPlan.resolvedSlotIdentifiers(in: schedule)

        let signature = makeSignature(plan: plan, resolvedIDs: resolvedIDs, muted: settings.notificationsMutedOnThisDevice)
        if !force && signature == lastSyncedSignature {
            return
        }

        let center = UNUserNotificationCenter.current()
        if !resolvedIDs.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: resolvedIDs)
        }

        let pending = await center.pendingNotificationRequests()
        let existingPromptIDs = pending
            .map(\.identifier)
            .filter { $0.hasPrefix(PromptNotificationIdentifiers.requestPrefix) }
        if !existingPromptIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: existingPromptIDs)
        }

        let notifSettings = await center.notificationSettings()
        let authorized = notifSettings.authorizationStatus == .authorized || notifSettings.authorizationStatus == .provisional
        guard authorized else {
            lastSyncedSignature = signature
            return
        }

        for item in plan {
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            content.categoryIdentifier = PromptNotificationIdentifiers.categoryID
            content.userInfo = [PromptNotificationIdentifiers.slotIDUserInfoKey: item.slotID]

            let comps = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: item.fireDate
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let request = UNNotificationRequest(
                identifier: item.identifier,
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }

        lastSyncedSignature = signature
    }

    private func makeSignature(
        plan: [PlannedPromptNotification],
        resolvedIDs: [String],
        muted: Bool
    ) -> String {
        let items = plan.map { "\($0.identifier):\($0.promptID):\($0.fireDate.timeIntervalSince1970)" }.joined(separator: "|")
        return "\(muted)#\(items)#\(resolvedIDs.joined(separator: ","))"
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let actionIdentifier = response.actionIdentifier
        let slotID = response.notification.request.content.userInfo[PromptNotificationIdentifiers.slotIDUserInfoKey] as? String

        await MainActor.run {
            switch actionIdentifier {
            case UNNotificationDefaultActionIdentifier, PromptNotificationIdentifiers.recordVoiceActionID:
                self.onOpenCapture?(.voice, slotID)
            case PromptNotificationIdentifiers.writeTextActionID:
                self.onOpenCapture?(.text, slotID)
            case PromptNotificationIdentifiers.snoozeActionID:
                if let slotID {
                    self.onSnooze?(slotID, 30)
                }
            case PromptNotificationIdentifiers.shuffleActionID:
                if let slotID {
                    self.onShuffle?(slotID)
                }
            case PromptNotificationIdentifiers.dismissActionID:
                if let slotID {
                    self.onDismiss?(slotID)
                }
            default:
                break
            }
        }
    }
}
