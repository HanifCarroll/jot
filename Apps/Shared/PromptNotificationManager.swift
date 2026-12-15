import Foundation
import JotCore
import UserNotifications

private struct UncheckedSendableBox<T>: @unchecked Sendable {
    let value: T
}

@MainActor
final class PromptNotificationManager: NSObject, UNUserNotificationCenterDelegate {
    var onOpenCapture: ((CaptureKind, String?, String?) -> Void)?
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
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if Thread.isMainThread {
            completionHandler([.banner, .sound, .list])
        } else {
            let box = UncheckedSendableBox(value: completionHandler)
            DispatchQueue.main.async {
                box.value([.banner, .sound, .list])
            }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let actionIdentifier = response.actionIdentifier
        let content = response.notification.request.content
        let slotID = content.userInfo[PromptNotificationIdentifiers.slotIDUserInfoKey] as? String
        let trimmedBody = content.body.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackBody = trimmedBody.isEmpty ? nil : trimmedBody

        if Thread.isMainThread {
            MainActor.assumeIsolated {
                self.handleNotificationAction(
                    actionIdentifier,
                    slotID: slotID,
                    fallbackPromptText: fallbackBody
                )
            }
            completionHandler()
        } else {
            let box = UncheckedSendableBox(value: completionHandler)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.handleNotificationAction(
                        actionIdentifier,
                        slotID: slotID,
                        fallbackPromptText: fallbackBody
                    )
                }
                box.value()
            }
        }
    }

    private func handleNotificationAction(
        _ actionIdentifier: String,
        slotID: String?,
        fallbackPromptText: String?
    ) {
        switch actionIdentifier {
        case UNNotificationDefaultActionIdentifier, PromptNotificationIdentifiers.recordVoiceActionID:
            onOpenCapture?(.voice, slotID, fallbackPromptText)
        case PromptNotificationIdentifiers.writeTextActionID:
            onOpenCapture?(.text, slotID, fallbackPromptText)
        case PromptNotificationIdentifiers.snoozeActionID:
            if let slotID {
                onSnooze?(slotID, 30)
            }
        case PromptNotificationIdentifiers.shuffleActionID:
            if let slotID {
                onShuffle?(slotID)
            }
        case PromptNotificationIdentifiers.dismissActionID:
            if let slotID {
                onDismiss?(slotID)
            }
        default:
            break
        }
    }
}
