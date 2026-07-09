// BatteryMonitor.swift
// BatteryGuard
// MVVM-ViewModel: steuert Timer, liest Batteriestatus, löst Benachrichtigungen/Pushover aus

import Foundation
import Combine
import Darwin
import IOKit.pwr_mgt

@MainActor
final class BatteryMonitor: ObservableObject {
    // MARK: - Persistente Einstellungen
    @Published var monitoringEnabled: Bool {
        didSet { persistSettings() }
    }
    @Published var threshold: Int { // 1..100
        didSet {
            if threshold < 1 { threshold = 1 }
            if threshold > 100 { threshold = 100 }
            persistSettings()
            updateAlarmState()
        }
    }
    @Published var pushoverEnabled: Bool { didSet { persistSettings() } }
    @Published var pushoverUserKey: String { didSet { persistSettings() } }
    @Published var pushoverAPIToken: String { didSet { persistSettings() } }
    @Published var deviceName: String { didSet { persistSettings() } }
    @Published var localNotificationsEnabled: Bool { didSet { persistSettings() } }
    @Published var localNotificationSoundName: String { didSet { persistSettings() } }
    @Published var localNotificationVolume: Double { didSet { persistSettings() } }
    @Published var pollingIntervalSeconds: Int { didSet { persistSettings() } }
    @Published var wakeForScheduledChecksEnabled: Bool { didSet { persistSettings() } }
    @Published var keepDisplayAwakeOnLockEnabled: Bool { didSet { persistSettings() } }
    @Published var keepDisplayAwakeOnlyOnACPower: Bool { didSet { persistSettings() } }

    // MARK: - Status
    @Published private(set) var currentState: BatteryState = BatteryManager.currentBatteryState()
    @Published private(set) var isAlarmActive = false
    @Published private(set) var wakeSchedulingStatusMessage: String?
    @Published private(set) var wakeSchedulingErrorMessage: String?
    @Published private(set) var displayAwakeErrorMessage: String?

    // Timer
    private var timer: DispatchSourceTimer?
    private var scheduledWakeDate: Date?
    private var wakeSchedulingRetryTask: Task<Void, Never>?
    private var wakeSchedulingFailureCount = 0
    private var displaySleepAssertionID = IOPMAssertionID(0)
    private var isScreenLocked = false

    // Manager
    private lazy var batteryManager: BatteryManager = BatteryManager { [weak self] state in
        Task { @MainActor in
            self?.handlePowerSourceChange(state: state)
        }
    }
    private let minimumPollingIntervalSeconds = 10
    private let maximumPollingIntervalSeconds = 10_800
    private let minimumWakeSchedulingRetrySeconds = 5
    private let maximumWakeSchedulingRetrySeconds = 60
    private let wakeHelperSocketPath = "/var/run/battery-alert-helper.sock"

    // UserDefaults Keys
    private let defaults = UserDefaults.standard
    private let kMonitoring = "monitoringEnabled"
    private let kThreshold = "threshold"
    private let kPushoverEnabled = "pushoverEnabled"
    private let kUserKey = "pushoverUserKey"
    private let kToken = "pushoverAPIToken"
    private let kDeviceName = "deviceName"
    private let kLocalNotificationsEnabled = "localNotificationsEnabled"
    private let kLocalNotificationSoundName = "localNotificationSoundName"
    private let kLocalNotificationVolume = "localNotificationVolume"
    private let kPollingIntervalSeconds = "pollingIntervalSeconds"
    private let kWakeForScheduledChecksEnabled = "wakeForScheduledChecksEnabled"
    private let kKeepDisplayAwakeOnLockEnabled = "keepDisplayAwakeOnLockEnabled"
    private let kKeepDisplayAwakeOnlyOnACPower = "keepDisplayAwakeOnlyOnACPower"

    init() {
        // Einstellungen laden
        let enabled = defaults.object(forKey: kMonitoring) as? Bool ?? true
        let storedThreshold = defaults.object(forKey: kThreshold) as? Int ?? 20
        let pushoverEnabled = defaults.object(forKey: kPushoverEnabled) as? Bool ?? true
        let userKey = defaults.string(forKey: kUserKey) ?? ""
        let token = defaults.string(forKey: kToken) ?? ""
        let storedDeviceName = defaults.string(forKey: kDeviceName)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let localEnabled = defaults.object(forKey: kLocalNotificationsEnabled) as? Bool ?? true
        let soundName = defaults.string(forKey: kLocalNotificationSoundName) ?? LocalNotificationSound.ping.rawValue
        let volume = defaults.object(forKey: kLocalNotificationVolume) as? Double ?? 1.0
        let pollingInterval = defaults.object(forKey: kPollingIntervalSeconds) as? Int ?? 10
        let wakeForScheduledChecks = defaults.object(forKey: kWakeForScheduledChecksEnabled) as? Bool ?? false
        let keepDisplayAwakeOnLock = defaults.object(forKey: kKeepDisplayAwakeOnLockEnabled) as? Bool ?? false
        let keepDisplayAwakeOnlyOnACPower = defaults.object(forKey: kKeepDisplayAwakeOnlyOnACPower) as? Bool ?? true

        self.monitoringEnabled = enabled
        self.threshold = min(max(storedThreshold, 1), 100)
        self.pushoverEnabled = pushoverEnabled
        self.pushoverUserKey = userKey
        self.pushoverAPIToken = token
        self.localNotificationsEnabled = localEnabled
        self.localNotificationSoundName = LocalNotificationSound(rawValue: soundName)?.rawValue ?? LocalNotificationSound.ping.rawValue
        self.localNotificationVolume = min(max(volume, 0), 1)
        self.pollingIntervalSeconds = min(max(pollingInterval, minimumPollingIntervalSeconds), maximumPollingIntervalSeconds)
        self.wakeForScheduledChecksEnabled = wakeForScheduledChecks
        self.keepDisplayAwakeOnLockEnabled = keepDisplayAwakeOnLock
        self.keepDisplayAwakeOnlyOnACPower = keepDisplayAwakeOnlyOnACPower
        if let storedDeviceName, !storedDeviceName.isEmpty {
            self.deviceName = storedDeviceName
        } else {
            self.deviceName = Self.defaultDeviceName
        }

        // Initialer Batteriestatus
        self.currentState = BatteryManager.currentBatteryState()
        updateAlarmState()
        _ = batteryManager

        if monitoringEnabled {
            startTimerIfNeeded()
            scheduleNextWakeIfNeeded()
        }

        // Notifications Berechtigung anfordern (einmalig, nicht blockierend)
        if localNotificationsEnabled {
            Task { await NotificationManager.shared.requestAuthorization() }
        }

        registerScreenLockObservers()
    }

    deinit {
        DistributedNotificationCenter.default().removeObserver(self)
        wakeSchedulingRetryTask?.cancel()
        if displaySleepAssertionID != 0 {
            IOPMAssertionRelease(displaySleepAssertionID)
            displaySleepAssertionID = 0
        }
    }

    // MARK: - Persistenz
    private func persistSettings() {
        defaults.set(monitoringEnabled, forKey: kMonitoring)
        defaults.set(threshold, forKey: kThreshold)
        defaults.set(pushoverEnabled, forKey: kPushoverEnabled)
        defaults.set(pushoverUserKey, forKey: kUserKey)
        defaults.set(pushoverAPIToken, forKey: kToken)
        defaults.set(deviceName, forKey: kDeviceName)
        defaults.set(localNotificationsEnabled, forKey: kLocalNotificationsEnabled)
        defaults.set(localNotificationSoundName, forKey: kLocalNotificationSoundName)
        defaults.set(localNotificationVolume, forKey: kLocalNotificationVolume)
        defaults.set(pollingIntervalSeconds, forKey: kPollingIntervalSeconds)
        defaults.set(wakeForScheduledChecksEnabled, forKey: kWakeForScheduledChecksEnabled)
        defaults.set(keepDisplayAwakeOnLockEnabled, forKey: kKeepDisplayAwakeOnLockEnabled)
        defaults.set(keepDisplayAwakeOnlyOnACPower, forKey: kKeepDisplayAwakeOnlyOnACPower)
    }

    private static var defaultDeviceName: String {
        let hostname = ProcessInfo.processInfo.hostName.trimmingCharacters(in: .whitespacesAndNewlines)
        return hostname.isEmpty ? "Mac" : hostname
    }

    private var notificationDeviceName: String {
        let trimmedName = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName.isEmpty ? Self.defaultDeviceName : trimmedName
    }

    private func updateAlarmState() {
        isAlarmActive = monitoringEnabled && !currentState.isOnACPower && currentState.percentage <= threshold
    }

    private var shouldKeepDisplayAwake: Bool {
        keepDisplayAwakeOnLockEnabled
            && isScreenLocked
            && (!keepDisplayAwakeOnlyOnACPower || currentState.isOnACPower)
    }

    // MARK: - Power Source Handling
    private func handlePowerSourceChange(state: BatteryState) {
        self.currentState = state
        updateAlarmState()

        if monitoringEnabled {
            startTimerIfNeeded()
        }

        updateDisplayAwakeAssertion()
    }

    // MARK: - Timer
    private func startTimerIfNeeded() {
        guard timer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        t.schedule(deadline: .now(), repeating: .seconds(pollingIntervalSeconds), leeway: .seconds(1))
        t.setEventHandler { [weak self] in
            Task { @MainActor in
                await self?.tick()
            }
        }
        t.activate()
        timer = t
    }

    private func stopTimer() {
        timer?.cancel()
        timer = nil
    }

    private var powerEventOwner: String {
        Bundle.main.bundleIdentifier ?? "BatteryGuard"
    }

    private func scheduleNextWakeIfNeeded(forceRetry: Bool = false) {
        guard monitoringEnabled, wakeForScheduledChecksEnabled else {
            cancelWakeSchedulingRetry()
            cancelScheduledWake()
            return
        }

        // Während ein automatischer Retry wartet, startet kein zweiter identischer Versuch.
        guard forceRetry || wakeSchedulingRetryTask == nil else { return }

        let wakeDate = Date(timeIntervalSinceNow: TimeInterval(pollingIntervalSeconds))
        cancelScheduledWake()

        let result = sendWakeHelperCommand("SCHEDULE \(wakeDate.timeIntervalSince1970) \(powerEventOwner)")
        if result == kIOReturnSuccess {
            scheduledWakeDate = wakeDate
            wakeSchedulingFailureCount = 0
            wakeSchedulingStatusMessage = wakeSchedulingStatus(for: wakeDate)
            wakeSchedulingErrorMessage = nil
        } else {
            scheduledWakeDate = nil
            wakeSchedulingStatusMessage = nil
            wakeSchedulingErrorMessage = wakeSchedulingMessage(for: result)
            scheduleWakeSchedulingRetry()
            print("Wake scheduling failed: \(result) - \(wakeSchedulingErrorMessage ?? "unknown error")")
        }
    }

    private func cancelScheduledWake() {
        guard let scheduledWakeDate else { return }

        let result = sendWakeHelperCommand("CANCEL \(scheduledWakeDate.timeIntervalSince1970) \(powerEventOwner)")
        if result != kIOReturnSuccess {
            print("Wake cancellation failed: \(result)")
        }
        self.scheduledWakeDate = nil
        wakeSchedulingStatusMessage = nil
    }

    private func sendWakeHelperCommand(_ command: String) -> IOReturn {
        let fileDescriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fileDescriptor >= 0 else { return kIOReturnError }
        defer { close(fileDescriptor) }

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let maxPathLength = MemoryLayout.size(ofValue: address.sun_path)
        guard wakeHelperSocketPath.utf8.count < maxPathLength else { return kIOReturnBadArgument }

        withUnsafeMutablePointer(to: &address.sun_path) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: maxPathLength) { buffer in
                _ = wakeHelperSocketPath.withCString { source in
                    strncpy(buffer, source, maxPathLength - 1)
                }
            }
        }

        let connected = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
                connect(fileDescriptor, socketAddress, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connected == 0 else { return kIOReturnNotPrivileged }

        let payload = command + "\n"
        let sent = payload.withCString { bytes in
            write(fileDescriptor, bytes, strlen(bytes))
        }
        guard sent == payload.utf8.count else { return kIOReturnError }

        var buffer = [CChar](repeating: 0, count: 128)
        let count = read(fileDescriptor, &buffer, buffer.count - 1)
        guard count > 0 else { return kIOReturnError }

        let response = String(cString: buffer).trimmingCharacters(in: .whitespacesAndNewlines)
        if response == "OK" { return kIOReturnSuccess }
        if response.hasPrefix("ERROR "), let code = Int32(response.dropFirst(6)) {
            return code
        }
        return kIOReturnError
    }

    private func wakeSchedulingMessage(for result: IOReturn) -> String {
        switch result {
        case kIOReturnNotPrivileged:
            return "Wake-Helper ist nicht installiert oder nicht erreichbar. Bitte den Installer ausführen."
        case kIOReturnUnsupported:
            return "Geplantes Aufwecken wird auf diesem System nicht unterstützt."
        case kIOReturnNotPermitted:
            return "Geplantes Aufwecken ist aktuell nicht gestattet."
        case kIOReturnNotFound:
            return "Geplantes Aufwecken wurde von macOS nicht bestätigt."
        default:
            return "Geplantes Aufwecken fehlgeschlagen (\(result))."
        }
    }

    private func wakeSchedulingStatus(for wakeDate: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .medium
        formatter.dateStyle = .none
        return "Nächstes geplantes Aufwecken: \(formatter.string(from: wakeDate))"
    }

    private func resetWakeSchedulingFailure() {
        wakeSchedulingFailureCount = 0
        wakeSchedulingErrorMessage = nil
        cancelWakeSchedulingRetry()
    }

    private func scheduleWakeSchedulingRetry() {
        guard wakeSchedulingRetryTask == nil else { return }

        wakeSchedulingFailureCount += 1
        let delaySeconds = wakeSchedulingRetryDelaySeconds()
        wakeSchedulingErrorMessage = "\(wakeSchedulingErrorMessage ?? "Geplantes Aufwecken fehlgeschlagen.") Automatischer Neuversuch in \(delaySeconds) s."

        wakeSchedulingRetryTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: UInt64(delaySeconds) * 1_000_000_000)
            } catch {
                return
            }

            await MainActor.run {
                guard let self else { return }
                self.wakeSchedulingRetryTask = nil
                self.scheduleNextWakeIfNeeded(forceRetry: true)
            }
        }
    }

    private func wakeSchedulingRetryDelaySeconds() -> Int {
        let intervalBasedDelay = max(minimumWakeSchedulingRetrySeconds, min(pollingIntervalSeconds / 2, maximumWakeSchedulingRetrySeconds))
        let failureBasedDelay = min(maximumWakeSchedulingRetrySeconds, minimumWakeSchedulingRetrySeconds * max(1, wakeSchedulingFailureCount))
        return min(intervalBasedDelay, failureBasedDelay)
    }

    private func cancelWakeSchedulingRetry() {
        wakeSchedulingRetryTask?.cancel()
        wakeSchedulingRetryTask = nil
    }

    // MARK: - Sperrbildschirm Display-Wachhaltung
    private func registerScreenLockObservers() {
        // macOS liefert Sperr-/Entsperrereignisse über DistributedNotificationCenter.
        // Die App läuft als Menüleisten-App im User-Kontext weiter, solange die Sitzung aktiv ist.
        let center = DistributedNotificationCenter.default()
        center.addObserver(
            self,
            selector: #selector(screenDidLock(_:)),
            name: Notification.Name("com.apple.screenIsLocked"),
            object: nil
        )
        center.addObserver(
            self,
            selector: #selector(screenDidUnlock(_:)),
            name: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil
        )
    }

    @objc private func screenDidLock(_ notification: Notification) {
        isScreenLocked = true
        updateDisplayAwakeAssertion()
    }

    @objc private func screenDidUnlock(_ notification: Notification) {
        isScreenLocked = false
        releaseDisplayAwakeAssertion()
    }

    private func updateDisplayAwakeAssertion() {
        guard shouldKeepDisplayAwake else {
            releaseDisplayAwakeAssertion()
            return
        }

        guard displaySleepAssertionID == 0 else { return }

        let reason = "BatteryGuard hält den Sperrbildschirm sichtbar" as CFString
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &displaySleepAssertionID
        )

        if result == kIOReturnSuccess {
            displayAwakeErrorMessage = nil
        } else {
            displaySleepAssertionID = 0
            displayAwakeErrorMessage = "Display-Wachhaltung fehlgeschlagen (\(result))."
            print("Display awake assertion failed: \(result)")
        }
    }

    private func releaseDisplayAwakeAssertion() {
        guard displaySleepAssertionID != 0 else { return }
        IOPMAssertionRelease(displaySleepAssertionID)
        displaySleepAssertionID = 0
        displayAwakeErrorMessage = nil
    }

    // MARK: - Takt
    private func tick() async {
        let state = BatteryManager.currentBatteryState()
        self.currentState = state
        updateAlarmState()
        scheduleNextWakeIfNeeded()

        // Der Alarm wird bewusst bei jedem Polling-Tick erneut ausgelöst,
        // solange Schwellwert unterschritten und kein Netzteil verbunden ist.
        guard isAlarmActive else { return }
        await notifyLowBattery(percentage: state.percentage)
    }

    // MARK: - Aktionen
    func setMonitoringEnabled(_ enabled: Bool) {
        monitoringEnabled = enabled
        updateAlarmState()
        if enabled {
            startTimerIfNeeded()
            scheduleNextWakeIfNeeded()
        } else {
            stopTimer()
            resetWakeSchedulingFailure()
            cancelScheduledWake()
        }
    }

    func setThreshold(_ value: Int) {
        threshold = min(max(value, 1), 100)
    }

    func setLocalNotificationVolume(_ value: Double) {
        localNotificationVolume = min(max(value, 0), 1)
    }

    func setPollingIntervalSeconds(_ value: Int) {
        let clampedValue = min(max(value, minimumPollingIntervalSeconds), maximumPollingIntervalSeconds)
        guard pollingIntervalSeconds != clampedValue else { return }
        pollingIntervalSeconds = clampedValue
        resetWakeSchedulingFailure()

        if timer != nil {
            stopTimer()
            if monitoringEnabled {
                startTimerIfNeeded()
            }
        }
        scheduleNextWakeIfNeeded()
    }

    func setWakeForScheduledChecksEnabled(_ enabled: Bool) {
        wakeForScheduledChecksEnabled = enabled
        resetWakeSchedulingFailure()
        if enabled {
            scheduleNextWakeIfNeeded()
        } else {
            cancelScheduledWake()
        }
    }

    func setKeepDisplayAwakeOnLockEnabled(_ enabled: Bool) {
        keepDisplayAwakeOnLockEnabled = enabled
        updateDisplayAwakeAssertion()
    }

    func setKeepDisplayAwakeOnlyOnACPower(_ enabled: Bool) {
        keepDisplayAwakeOnlyOnACPower = enabled
        updateDisplayAwakeAssertion()
    }

    func handleSystemWake() {
        Task {
            // Nach einem Wake sind IOKit-Batteriewerte nicht immer sofort stabil.
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            await tick()
        }
    }

    func sendTestLocalNotification() {
        Task {
            await NotificationManager.shared.sendLowBatteryNotification(
                percentage: max(1, threshold),
                deviceName: notificationDeviceName,
                isEnabled: localNotificationsEnabled,
                soundName: localNotificationSoundName,
                volume: localNotificationVolume
            )
        }
    }

    func sendTestPushover() {
        guard pushoverEnabled else { return }

        Task {
            do {
                try await PushoverManager.shared.sendLowBattery(userKey: pushoverUserKey, apiToken: pushoverAPIToken, percentage: max(1, threshold), deviceName: notificationDeviceName)
                print("Pushover Test gesendet")
            } catch {
                print("Pushover Test fehlgeschlagen: \(error)")
            }
        }
    }

    private func notifyLowBattery(percentage: Int) async {
        await NotificationManager.shared.sendLowBatteryNotification(
            percentage: percentage,
            deviceName: notificationDeviceName,
            isEnabled: localNotificationsEnabled,
            soundName: localNotificationSoundName,
            volume: localNotificationVolume
        )
        guard pushoverEnabled else { return }

        do {
            try await PushoverManager.shared.sendLowBattery(userKey: pushoverUserKey, apiToken: pushoverAPIToken, percentage: percentage, deviceName: notificationDeviceName)
        } catch {
            print("Pushover Fehler: \(error)")
        }
    }
}
