import Foundation
import JotCore
import Observation

@MainActor
@Observable
public final class JotAppModel {
    public private(set) var containerLocation: ContainerLocation
    public private(set) var records: [CaptureRecord] = []
    public private(set) var schedule: PromptSchedule?
    public private(set) var customPrompts: [PromptItem] = []
    public private(set) var browseablePrompts: [PromptItem] = []
    public private(set) var engagedPromptSlotID: String?
    public private(set) var lastSavedMessage: String?
    public private(set) var notificationPermissionGranted: Bool = false
    public var errorMessage: String?

    public var onOpenCaptureRequested: ((CaptureKind) -> Void)?

    public var settings: JotSettings {
        didSet {
            saveSettings()
            refreshBrowseablePrompts()
            Task {
                await notificationManager.syncNotifications(schedule: schedule, settings: settings)
            }
        }
    }

    public let recorder = AudioRecorder()
    public let player = AudioPlayer()
    private let notificationManager = PromptNotificationManager()

    private let captureStore: CaptureStore
    private let statusStore: StatusStore
    private let promptStore: PromptStore
    private let promptScheduler: PromptScheduler
    private var refreshTimer: Timer?
    private var toastClearTask: Task<Void, Never>?

    private static let settingsDefaultsKey = "JotAppSettingsV1"

    public init() {
        let resolved: ContainerLocation
        do {
            resolved = try ContainerLocator.resolveContainer()
        } catch {
            let fallbackRoot = FileManager.default.temporaryDirectory
                .appendingPathComponent("JotFallbackContainer", isDirectory: true)
            try? ContainerLocator.ensureSubdirectories(at: fallbackRoot)
            resolved = ContainerLocation(rootURL: fallbackRoot, isICloud: false, containerIdentifier: nil)
        }

        self.containerLocation = resolved
        self.captureStore = CaptureStore(rootURL: resolved.rootURL)
        self.statusStore = StatusStore(rootURL: resolved.rootURL)
        self.promptStore = PromptStore(rootURL: resolved.rootURL)
        self.promptScheduler = PromptScheduler(promptStore: self.promptStore)
        self.settings = Self.loadSettings()

        configureNotificationManager()
        refresh()
        startRefreshTimer()
        Task {
            await refreshNotificationPermission()
        }
    }

    public var activePromptSlot: ScheduledPromptSlot? {
        schedule?.activeSlot(at: Date())
    }

    public var engagedPromptSlot: ScheduledPromptSlot? {
        guard let slotID = engagedPromptSlotID,
              let slot = schedule?.slots.first(where: { $0.id == slotID }),
              !slot.isResolved else {
            return nil
        }
        return slot
    }

    public func engagePromptSlot(id: String) {
        engagedPromptSlotID = id
        refreshBrowseablePrompts()
    }

    public func clearEngagedPromptSlot() {
        guard engagedPromptSlotID != nil else { return }
        engagedPromptSlotID = nil
        refreshBrowseablePrompts()
    }

    public func refresh() {
        do {
            let captures = try captureStore.loadAllCaptures()
            let statuses = statusStore.loadAllStatuses()
            records = captures.map { CaptureRecord(capture: $0, status: statuses[$0.id]) }
        } catch {
            errorMessage = error.localizedDescription
        }

        customPrompts = promptStore.loadCustomPrompts()
        do {
            schedule = try promptScheduler.ensureTodaySchedule(settings: settings)
        } catch {
            errorMessage = error.localizedDescription
        }
        refreshBrowseablePrompts()
        Task {
            await notificationManager.syncNotifications(schedule: schedule, settings: settings)
        }
    }

    public func saveTextCapture(_ text: String, prompt: PromptItem?, slotID: String?) {
        do {
            let saved = try captureStore.saveTextCapture(text: text, prompt: prompt)
            if let slotID {
                schedule = try promptScheduler.markAnswered(slotID: slotID)
                if slotID == engagedPromptSlotID {
                    engagedPromptSlotID = nil
                }
            }
            refresh()
            showToast(saved.promptText != nil ? "Prompted entry saved" : "Text entry saved")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func stopAndSaveVoiceCapture(prompt: PromptItem?, slotID: String?) {
        do {
            let result = try recorder.stopRecording()
            defer {
                try? FileManager.default.removeItem(at: result.url)
            }
            let saved = try captureStore.saveVoiceCapture(
                tempAudioURL: result.url,
                durationSeconds: result.duration,
                prompt: prompt
            )
            if let slotID {
                schedule = try promptScheduler.markAnswered(slotID: slotID)
                if slotID == engagedPromptSlotID {
                    engagedPromptSlotID = nil
                }
            }
            refresh()
            showToast(saved.promptText != nil ? "Prompted voice note saved" : "Voice note saved")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func importWatchCapture(_ capture: Capture, tempAudioURL: URL) {
        defer {
            try? FileManager.default.removeItem(at: tempAudioURL)
        }
        do {
            let imported = try captureStore.importTransferredCapture(capture, audioURL: tempAudioURL)
            if let promptID = imported.promptID,
               let activeSlot = activePromptSlot,
               activeSlot.prompt.id == promptID {
                schedule = try promptScheduler.markAnswered(slotID: activeSlot.id, at: imported.createdAt)
            }
            refresh()
            showToast("Apple Watch voice note synced")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func shuffleActivePrompt() {
        guard let slot = engagedPromptSlot else { return }
        shufflePrompt(slotID: slot.id)
    }

    public func dismissActivePrompt() {
        guard let slot = engagedPromptSlot else { return }
        dismissPrompt(slotID: slot.id)
    }

    public func snoozeActivePrompt(minutes: Int = 30) {
        guard let slot = engagedPromptSlot else { return }
        snoozePrompt(slotID: slot.id, minutes: minutes)
    }

    public func shufflePrompt(slotID: String) {
        do {
            schedule = try promptScheduler.shuffle(slotID: slotID, settings: settings)
            refreshBrowseablePrompts()
            Task {
                await notificationManager.syncNotifications(schedule: schedule, settings: settings)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func dismissPrompt(slotID: String) {
        do {
            schedule = try promptScheduler.dismiss(slotID: slotID)
            if slotID == engagedPromptSlotID {
                engagedPromptSlotID = nil
            }
            refreshBrowseablePrompts()
            Task {
                await notificationManager.syncNotifications(schedule: schedule, settings: settings)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func snoozePrompt(slotID: String, minutes: Int = 30) {
        do {
            schedule = try promptScheduler.snooze(slotID: slotID, byMinutes: minutes)
            if slotID == engagedPromptSlotID {
                engagedPromptSlotID = nil
            }
            refreshBrowseablePrompts()
            Task {
                await notificationManager.syncNotifications(schedule: schedule, settings: settings)
            }
            showToast("Snoozed for \(minutes)m")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func requestNotificationPermission() {
        Task {
            let granted = await notificationManager.requestAuthorization()
            notificationPermissionGranted = granted
            await notificationManager.syncNotifications(schedule: schedule, settings: settings, force: true)
        }
    }

    public func refreshNotificationPermission() async {
        let status = await notificationManager.authorizationStatus()
        notificationPermissionGranted = (status == .authorized || status == .provisional)
    }

    public func regenerateTodaySchedule() {
        do {
            var rng = SystemRandomNumberGenerator()
            let fresh = promptScheduler.generateSchedule(for: Date(), settings: settings, using: &rng)
            try promptStore.saveSchedule(fresh)
            schedule = fresh
            refreshBrowseablePrompts()
            showToast("Prompt schedule refreshed")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func togglePlayback(for record: CaptureRecord) {
        guard let url = record.audioURL(in: captureStore) else { return }
        do {
            try player.togglePlayback(captureID: record.id, url: url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func retryImport(for record: CaptureRecord) {
        do {
            try statusStore.clearFailedStatus(id: record.id)
            refresh()
            showToast("Queued for retry")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func deleteCapture(_ record: CaptureRecord) {
        if player.playingCaptureID == record.id {
            player.stop()
        }
        do {
            try captureStore.deleteCapture(id: record.id)
            try statusStore.deleteStatus(id: record.id)
            refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func addCustomPrompt(text: String, language: PromptLanguage) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let item = PromptItem(
            id: "custom-\(UUID().uuidString.lowercased())",
            text: trimmed,
            language: language,
            category: "custom",
            generatedAt: Date(),
            source: .custom
        )
        var updated = customPrompts
        updated.insert(item, at: 0)
        do {
            try promptStore.saveCustomPrompts(updated)
            customPrompts = updated
            refreshBrowseablePrompts()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func removeCustomPrompt(id: String) {
        let updated = customPrompts.filter { $0.id != id }
        do {
            try promptStore.saveCustomPrompts(updated)
            customPrompts = updated
            refreshBrowseablePrompts()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func audioURL(for record: CaptureRecord) -> URL? {
        record.audioURL(in: captureStore)
    }

    private func refreshBrowseablePrompts() {
        let now = Date()
        var reservedIDs = Set(
            (schedule?.slots ?? [])
                .filter { !$0.isResolved && $0.effectiveFireDate > now }
                .map(\.prompt.id)
        )
        if let engagedID = engagedPromptSlot?.prompt.id {
            reservedIDs.insert(engagedID)
        }

        let answeredIDs = Set(records.compactMap { $0.capture.promptID })
        var list = promptScheduler.provider.browseablePrompts(
            settings: settings,
            excludingIDs: reservedIDs.union(answeredIDs)
        )
        if list.isEmpty {
            list = promptScheduler.provider.browseablePrompts(
                settings: settings,
                excludingIDs: reservedIDs
            )
        }
        if list != browseablePrompts {
            browseablePrompts = list
        }
    }

    private func configureNotificationManager() {
        notificationManager.onOpenCapture = { [weak self] mode, slotID in
            if let slotID {
                self?.engagePromptSlot(id: slotID)
            }
            JotDeepLinkRouter.shared.open(.capture(mode: mode, autoStart: false))
            self?.onOpenCaptureRequested?(mode)
        }
        notificationManager.onSnooze = { [weak self] slotID, minutes in
            self?.snoozePrompt(slotID: slotID, minutes: minutes)
        }
        notificationManager.onShuffle = { [weak self] slotID in
            self?.shufflePrompt(slotID: slotID)
        }
        notificationManager.onDismiss = { [weak self] slotID in
            self?.dismissPrompt(slotID: slotID)
        }
    }

    private func showToast(_ message: String) {
        lastSavedMessage = message
        toastClearTask?.cancel()
        toastClearTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            self?.lastSavedMessage = nil
        }
    }

    private func startRefreshTimer() {
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    private func saveSettings() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        UserDefaults.standard.set(data, forKey: Self.settingsDefaultsKey)
    }

    private static func loadSettings() -> JotSettings {
        guard let data = UserDefaults.standard.data(forKey: settingsDefaultsKey),
              let decoded = try? JSONDecoder().decode(JotSettings.self, from: data) else {
            return JotSettings()
        }
        return decoded
    }
}
