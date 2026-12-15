import Foundation
import JotCore
import Observation

@MainActor
@Observable
public final class JotAppModel {
    public private(set) var containerLocation: ContainerLocation
    public private(set) var records: [CaptureRecord] = []
    public private(set) var hasCompletedInitialLoad: Bool = false
    public private(set) var schedule: PromptSchedule?
    public private(set) var customPrompts: [PromptItem] = []
    public private(set) var browseablePrompts: [PromptItem] = []
    public private(set) var engagedPromptSlotID: String?
    public var selectedLibraryPrompt: PromptItem?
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

    public static let shared = JotAppModel()

    #if os(iOS)
    public let recorder: AudioRecorder = JotBackgroundRecordingController.shared.recorder
    #else
    public let recorder = AudioRecorder()
    #endif
    public let player = AudioPlayer()
    private let notificationManager = PromptNotificationManager()

    private var captureStore: CaptureStore
    private var statusStore: StatusStore
    private var promptStore: PromptStore
    private var promptScheduler: PromptScheduler
    private var refreshTimer: Timer?
    private var toastClearTask: Task<Void, Never>?
    private var containerResolutionTask: Task<Void, Never>?
    private var isContainerResolved: Bool = false
    private var refreshTask: Task<Void, Never>?
    private var engagedPromptFallbackText: String?

    private static let settingsDefaultsKey = "JotAppSettingsV1"
    private static let lastContainerPathKey = "JotLastContainerPathV1"
    private static let lastContainerIsICloudKey = "JotLastContainerIsICloudV1"

    public init() {
        let initialLocation = Self.fastInitialContainerLocation()
        self.containerLocation = initialLocation
        self.captureStore = CaptureStore(rootURL: initialLocation.rootURL)
        self.statusStore = StatusStore(rootURL: initialLocation.rootURL)
        let initialPromptStore = PromptStore(rootURL: initialLocation.rootURL)
        self.promptStore = initialPromptStore
        self.promptScheduler = PromptScheduler(promptStore: initialPromptStore)
        self.settings = Self.loadSettings()
        self.records = Self.loadCachedRecords()
        refreshBrowseablePrompts()

        configureNotificationManager()
        #if os(iOS)
        configureBackgroundRecordingController()
        #endif
        startRefreshTimer()
        self.containerResolutionTask = Task { [weak self] in
            await self?.resolveContainerAndRefresh()
        }
        Task {
            await refreshNotificationPermission()
        }
    }

    private static func fastInitialContainerLocation() -> ContainerLocation {
        let fm = FileManager.default
        let configuredID = ContainerLocator.configuredContainerIdentifier()
        if let cachedPath = UserDefaults.standard.string(forKey: lastContainerPathKey),
           !cachedPath.isEmpty,
           fm.fileExists(atPath: cachedPath) {
            return ContainerLocation(
                rootURL: URL(fileURLWithPath: cachedPath, isDirectory: true),
                isICloud: UserDefaults.standard.bool(forKey: lastContainerIsICloudKey),
                containerIdentifier: configuredID
            )
        }
        if let appSupport = try? fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ) {
            let localRoot = appSupport
                .appendingPathComponent("Jot", isDirectory: true)
                .appendingPathComponent("Container", isDirectory: true)
            try? ContainerLocator.ensureSubdirectories(at: localRoot, fileManager: fm)
            return ContainerLocation(
                rootURL: localRoot,
                isICloud: false,
                containerIdentifier: configuredID
            )
        }
        let fallbackRoot = fm.temporaryDirectory.appendingPathComponent("JotFallbackContainer", isDirectory: true)
        try? ContainerLocator.ensureSubdirectories(at: fallbackRoot, fileManager: fm)
        return ContainerLocation(rootURL: fallbackRoot, isICloud: false, containerIdentifier: configuredID)
    }

    private func resolveContainerAndRefresh() async {
        let resolved: ContainerLocation = await Task.detached(priority: .userInitiated) {
            do {
                return try ContainerLocator.resolveContainer()
            } catch {
                let fallbackRoot = FileManager.default.temporaryDirectory
                    .appendingPathComponent("JotFallbackContainer", isDirectory: true)
                try? ContainerLocator.ensureSubdirectories(at: fallbackRoot)
                return ContainerLocation(rootURL: fallbackRoot, isICloud: false, containerIdentifier: nil)
            }
        }.value

        UserDefaults.standard.set(resolved.rootURL.path, forKey: Self.lastContainerPathKey)
        UserDefaults.standard.set(resolved.isICloud, forKey: Self.lastContainerIsICloudKey)

        if resolved != containerLocation {
            containerLocation = resolved
            captureStore = CaptureStore(rootURL: resolved.rootURL)
            statusStore = StatusStore(rootURL: resolved.rootURL)
            promptStore = PromptStore(rootURL: resolved.rootURL)
            promptScheduler = PromptScheduler(promptStore: promptStore)
        }

        isContainerResolved = true
        await recoverInterruptedRecordingsIfNeeded()
        await performRefresh()
    }

    private func ensureContainerResolved() async {
        await containerResolutionTask?.value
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

    public func selectLibraryPrompt(_ prompt: PromptItem?) {
        if prompt != nil {
            clearEngagedPromptSlot()
        }
        selectedLibraryPrompt = prompt
    }

    public func engagePromptSlot(id: String, fallbackPromptText: String? = nil) {
        selectedLibraryPrompt = nil
        engagedPromptSlotID = id
        engagedPromptFallbackText = fallbackPromptText
        applyStaleEngagedPromptFallbackIfNeeded()
        refreshBrowseablePrompts()
    }

    private func applyStaleEngagedPromptFallbackIfNeeded() {
        guard let slotID = engagedPromptSlotID,
              let fallbackText = engagedPromptFallbackText,
              schedule != nil else {
            return
        }
        if engagedPromptSlot == nil {
            selectedLibraryPrompt = PromptItem(
                id: slotID,
                text: fallbackText,
                language: .en,
                category: "prompt",
                source: .custom
            )
            engagedPromptSlotID = nil
            engagedPromptFallbackText = nil
        }
    }

    public func clearEngagedPromptSlot() {
        engagedPromptFallbackText = nil
        guard engagedPromptSlotID != nil else { return }
        engagedPromptSlotID = nil
        refreshBrowseablePrompts()
    }

    public func refresh() {
        Task { @MainActor [weak self] in
            await self?.refreshAsync()
        }
    }

    public func refreshAsync() async {
        if !isContainerResolved {
            await containerResolutionTask?.value
            return
        }
        await performRefresh()
    }

    private func performRefresh() async {
        if let active = refreshTask {
            await active.value
            return
        }

        let rootURL = containerLocation.rootURL
        let currentSettings = settings
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.refreshTask = nil }

            let loaded = await Task.detached(priority: .utility) { () -> (
                records: [CaptureRecord]?,
                customPrompts: [PromptItem],
                schedule: PromptSchedule?,
                errorMessage: String?
            ) in
                let cStore = CaptureStore(rootURL: rootURL)
                let sStore = StatusStore(rootURL: rootURL)
                let pStore = PromptStore(rootURL: rootURL)
                let pScheduler = PromptScheduler(promptStore: pStore)

                var firstError: String?
                var loadedRecords: [CaptureRecord]?
                do {
                    let captures = try cStore.loadAllCaptures()
                    let statuses = sStore.loadAllStatuses()
                    loadedRecords = captures.map { CaptureRecord(capture: $0, status: statuses[$0.id]) }
                } catch {
                    firstError = error.localizedDescription
                }

                let custom = pStore.loadCustomPrompts()
                var loadedSchedule: PromptSchedule?
                do {
                    loadedSchedule = try pScheduler.ensureTodaySchedule(settings: currentSettings)
                } catch {
                    if firstError == nil {
                        firstError = error.localizedDescription
                    }
                }
                return (loadedRecords, custom, loadedSchedule, firstError)
            }.value

            if let loadedRecords = loaded.records {
                records = loadedRecords
                Task.detached(priority: .utility) {
                    Self.saveCachedRecords(loadedRecords)
                }
            }
            hasCompletedInitialLoad = true
            customPrompts = loaded.customPrompts
            if let loadedSchedule = loaded.schedule {
                schedule = loadedSchedule
                applyStaleEngagedPromptFallbackIfNeeded()
            }
            if let err = loaded.errorMessage {
                errorMessage = err
            }
            refreshBrowseablePrompts()
            await notificationManager.syncNotifications(schedule: schedule, settings: settings)
        }
        refreshTask = task
        await task.value
    }

    public func startVoiceRecording(promptText: String? = nil) async throws {
        #if os(iOS)
        try await JotBackgroundRecordingController.shared.startRecording(
            promptText: promptText ?? engagedPromptSlot?.prompt.text,
            requireLiveActivity: false
        )
        #else
        let activePrompt = promptText != nil ? (selectedLibraryPrompt ?? engagedPromptSlot?.prompt) : nil
        let activeSlotID = (promptText != nil && selectedLibraryPrompt == nil) ? engagedPromptSlot?.id : nil
        try await recorder.startRecording(prompt: activePrompt, promptSlotID: activeSlotID)
        #endif
    }

    public func pauseVoiceRecording() {
        #if os(iOS)
        JotBackgroundRecordingController.shared.pauseRecording()
        #else
        recorder.pauseRecording()
        #endif
    }

    public func resumeVoiceRecording() {
        #if os(iOS)
        JotBackgroundRecordingController.shared.resumeRecording()
        #else
        recorder.resumeRecording()
        #endif
    }

    public func discardVoiceRecording() {
        #if os(iOS)
        JotBackgroundRecordingController.shared.discardRecording()
        #else
        recorder.discardRecording()
        #endif
    }

    public func togglePauseVoiceRecording() {
        #if os(iOS)
        JotBackgroundRecordingController.shared.togglePauseRecording()
        #else
        if recorder.state == .recording {
            pauseVoiceRecording()
        } else if recorder.state == .paused {
            resumeVoiceRecording()
        }
        #endif
    }

    public func toggleBackgroundVoiceRecording() async throws {
        #if os(iOS)
        try await JotBackgroundRecordingController.shared.toggleBackgroundRecording()
        #else
        if recorder.state == .idle {
            clearEngagedPromptSlot()
            try await startVoiceRecording(promptText: nil)
        } else {
            await stopAndSaveVoiceCaptureAsync(
                prompt: engagedPromptSlot?.prompt,
                slotID: engagedPromptSlot?.id
            )
        }
        #endif
    }

    public func saveTextCapture(_ text: String, prompt: PromptItem?, slotID: String?) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.ensureContainerResolved()
            do {
                let saved = try self.captureStore.saveTextCapture(text: text, prompt: prompt)
                if let slotID {
                    self.schedule = try self.promptScheduler.markAnswered(slotID: slotID)
                    if slotID == self.engagedPromptSlotID {
                        self.engagedPromptSlotID = nil
                    }
                }
                if prompt != nil {
                    self.selectedLibraryPrompt = nil
                }
                await self.refreshAsync()
                self.showToast(saved.promptText != nil ? "Prompted entry saved" : "Text entry saved")
            } catch {
                self.errorMessage = error.localizedDescription
            }
        }
    }

    public func stopAndSaveVoiceCapture(prompt: PromptItem?, slotID: String?) {
        Task { @MainActor [weak self] in
            await self?.stopAndSaveVoiceCaptureAsync(prompt: prompt, slotID: slotID)
        }
    }

    public func stopAndSaveVoiceCaptureAsync(prompt: PromptItem?, slotID: String?) async {
        #if os(iOS)
        await JotBackgroundRecordingController.shared.stopAndSave(prompt: prompt, slotID: slotID)
        #else
        do {
            let result = try recorder.stopRecording()
            defer {
                try? FileManager.default.removeItem(at: result.url)
            }
            await ensureContainerResolved()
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
            if prompt != nil {
                selectedLibraryPrompt = nil
            }
            await refreshAsync()
            showToast(saved.promptText != nil ? "Prompted voice note saved" : "Voice note saved")
        } catch {
            errorMessage = error.localizedDescription
        }
        #endif
    }

    public func recoverInterruptedRecordingsIfNeeded() async {
        let activeURL = recorder.activeRecordingURL
        let recovered = await Task.detached(priority: .utility) {
            AudioRecoveryManager.recoverInterruptedRecordings(excluding: activeURL)
        }.value
        guard !recovered.isEmpty else { return }

        var recoveredCount = 0
        for item in recovered {
            do {
                let timeZone = TimeZone(identifier: item.timezone) ?? .current
                _ = try captureStore.saveVoiceCapture(
                    tempAudioURL: item.audioURL,
                    durationSeconds: item.durationSeconds,
                    device: item.device,
                    prompt: item.prompt,
                    createdAt: item.createdAt,
                    timeZone: timeZone
                )
                if let slotID = item.promptSlotID {
                    schedule = try promptScheduler.markAnswered(slotID: slotID)
                    if slotID == engagedPromptSlotID {
                        engagedPromptSlotID = nil
                    }
                }
                item.cleanupFiles()
                recoveredCount += 1
            } catch {
                try? FileManager.default.removeItem(at: item.audioURL)
            }
        }

        if recoveredCount > 0 {
            showToast(recoveredCount == 1 ? "Recovered interrupted voice note" : "Recovered \(recoveredCount) interrupted voice notes")
        }
    }

    #if os(iOS)
    private func configureBackgroundRecordingController() {
        let controller = JotBackgroundRecordingController.shared
        controller.onWillStartUnpromptedRecording = { [weak self] in
            self?.clearEngagedPromptSlot()
        }
        controller.onResolveActivePrompt = { [weak self] in
            if let libraryPrompt = self?.selectedLibraryPrompt {
                return (libraryPrompt, nil)
            }
            return (self?.engagedPromptSlot?.prompt, self?.engagedPromptSlot?.id)
        }
        controller.onDidSaveCapture = { [weak self] saved, slotID in
            guard let self else { return }
            await self.ensureContainerResolved()
            if let slotID {
                do {
                    self.schedule = try self.promptScheduler.markAnswered(slotID: slotID)
                } catch {
                    self.errorMessage = error.localizedDescription
                }
                if slotID == self.engagedPromptSlotID {
                    self.engagedPromptSlotID = nil
                }
            }
            if saved.promptText != nil {
                self.selectedLibraryPrompt = nil
            }
            await self.refreshAsync()
            self.showToast(saved.promptText != nil ? "Prompted voice note saved" : "Voice note saved")
        }
        controller.onError = { [weak self] message in
            self?.errorMessage = message
        }
    }
    #endif

    public func importWatchCaptureAsync(_ capture: Capture, tempAudioURL: URL) async throws {
        await ensureContainerResolved()
        let rootURL = containerLocation.rootURL
        let imported = try await Task.detached(priority: .userInitiated) {
            let store = CaptureStore(rootURL: rootURL)
            return try store.importTransferredCapture(capture, audioURL: tempAudioURL)
        }.value
        if let promptID = imported.promptID,
           let activeSlot = activePromptSlot,
           activeSlot.prompt.id == promptID {
            schedule = try? promptScheduler.markAnswered(slotID: activeSlot.id, at: imported.createdAt)
        }
        await refreshAsync()
        showToast("Apple Watch voice note synced")
    }

    public func importWatchCapture(_ capture: Capture, tempAudioURL: URL) {
        Task { @MainActor [weak self] in
            defer {
                try? FileManager.default.removeItem(at: tempAudioURL)
            }
            guard let self else { return }
            do {
                try await self.importWatchCaptureAsync(capture, tempAudioURL: tempAudioURL)
            } catch {
                self.errorMessage = error.localizedDescription
            }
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
            records.removeAll { $0.id == record.id }
            let updatedRecords = records
            Task.detached(priority: .utility) {
                Self.saveCachedRecords(updatedRecords)
            }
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
        notificationManager.onOpenCapture = { [weak self] mode, slotID, fallbackPromptText in
            if let slotID {
                self?.engagePromptSlot(id: slotID, fallbackPromptText: fallbackPromptText)
            } else if let fallbackPromptText {
                self?.selectLibraryPrompt(
                    PromptItem(
                        id: "notification-\(UUID().uuidString)",
                        text: fallbackPromptText,
                        language: .en,
                        category: "prompt",
                        source: .custom
                    )
                )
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
                await self?.refreshAsync()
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

    nonisolated private static func cachedRecordsURL(fileManager: FileManager = .default) -> URL {
        let appSupport = (try? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? fileManager.temporaryDirectory
        return appSupport
            .appendingPathComponent("Jot", isDirectory: true)
            .appendingPathComponent("cached_records.json")
    }

    nonisolated private static func loadCachedRecords() -> [CaptureRecord] {
        let url = cachedRecordsURL()
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JotJSONCodec.decode([CaptureRecord].self, from: data) else {
            return []
        }
        return decoded
    }

    nonisolated private static func saveCachedRecords(_ records: [CaptureRecord]) {
        let fm = FileManager.default
        let url = cachedRecordsURL(fileManager: fm)
        do {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JotJSONCodec.encode(records)
            try data.write(to: url, options: [.atomic])
        } catch {
            // Best-effort local cache; iCloud container remains source of truth.
        }
    }
}
