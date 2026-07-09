// NotificationManager.swift
// BatteryGuard
// Verwaltet lokale UserNotifications und lokale Warntöne

import AppKit
import Foundation
import UserNotifications

final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private var activeSound: NSSound?
    private var soundTask: Task<Void, Never>?

    private override init() {
        super.init()
        // Damit lokale Hinweise auch sichtbar werden, während die Menüleisten-App aktiv ist.
        UNUserNotificationCenter.current().delegate = self
    }

    /// Fordert beim ersten Start die Berechtigung an.
    func requestAuthorization() async {
        do {
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .notDetermined else { return }

            let granted = try await center.requestAuthorization(options: [.alert])
            if !granted {
                print("Notification permission not granted")
            }
        } catch {
            print("Notification authorization error: \(error)")
        }
    }

    func sendLowBatteryNotification(
        percentage: Int,
        deviceName: String,
        isEnabled: Bool,
        soundName: String,
        volume: Double
    ) async {
        guard isEnabled else { return }

        await requestAuthorization()

        // Der Ton wird separat über NSSound abgespielt, weil UserNotifications
        // keine frei einstellbare Lautstärke pro Benachrichtigung anbieten.
        playSound(named: soundName, volume: volume)

        let content = UNMutableNotificationContent()
        content.title = "Batterie niedrig: \(deviceName)"
        content.body = "\(deviceName): Der Akkustand ist auf \(percentage) % gefallen."
        content.sound = nil

        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        do {
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            print("Failed to schedule notification: \(error)")
        }
    }

    private func playSound(named soundName: String, volume: Double) {
        let profile = LocalNotificationSound(rawValue: soundName) ?? .ping
        let clampedVolume = Float(min(max(volume, 0), 1))

        // Wiederholte Alarme ersetzen den gerade laufenden Sound,
        // damit keine überlappenden Sequenzen entstehen.
        soundTask?.cancel()
        activeSound?.stop()

        soundTask = Task { [weak self] in
            for soundName in profile.soundSequence {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self?.playSingleSound(named: soundName, volume: clampedVolume)
                }

                if profile.soundDelayNanoseconds > 0 {
                    try? await Task.sleep(nanoseconds: profile.soundDelayNanoseconds)
                }
            }
        }
    }

    @MainActor
    private func playSingleSound(named soundName: String, volume: Float) {
        guard let sound = NSSound(named: NSSound.Name(soundName)) else {
            NSSound.beep()
            return
        }

        activeSound?.stop()
        sound.volume = volume
        activeSound = sound
        sound.play()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list])
    }
}
