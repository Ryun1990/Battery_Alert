// SettingsView.swift
// BatteryGuard
// SwiftUI-Einstellungen für Menüleisten-Menü

import SwiftUI

struct SettingsView: View {
    @ObservedObject var monitor: BatteryMonitor

    // NumberFormatter werden als State gehalten, damit SwiftUI sie nicht bei jedem Body-Lauf neu erzeugt.
    @State private var numberFormatter = IntegerNumberFormatter()
    @State private var pollingIntervalFormatter = PollingIntervalNumberFormatter()
    @State private var isBatterySectionExpanded = true
    @State private var isDisplaySectionExpanded = true

    private var formattedPollingInterval: String {
        let seconds = monitor.pollingIntervalSeconds
        if seconds < 60 {
            return "\(seconds) s"
        }

        let minutes = seconds / 60
        let remainingSeconds = seconds % 60
        if remainingSeconds == 0 {
            return "\(minutes) min"
        }

        return "\(minutes) min \(remainingSeconds) s"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DisclosureGroup(isExpanded: $isBatterySectionExpanded) {
                batteryMonitoringSection
                    .padding(.top, 8)
            } label: {
                sectionLabel(title: "Akku-Überwachung", isActive: monitor.monitoringEnabled)
            }

            Divider()

            DisclosureGroup(isExpanded: $isDisplaySectionExpanded) {
                displayAwakeSection
                    .padding(.top, 8)
            } label: {
                sectionLabel(title: "Display beim Sperren wach halten", isActive: monitor.keepDisplayAwakeOnLockEnabled)
            }
        }
        .padding(12)
        .frame(minWidth: 320)
    }

    private func sectionLabel(title: String, isActive: Bool) -> some View {
        HStack {
            Text(title)
                .font(.headline)
            Spacer()
            Text(isActive ? "Aktiv" : "Aus")
                .font(.caption)
                .foregroundStyle(isActive ? .green : .secondary)
        }
    }

    private var batteryMonitoringSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(get: { monitor.monitoringEnabled }, set: { monitor.setMonitoringEnabled($0) })) {
                Text("Akku-Überwachung aktivieren")
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Abfragezyklus")
                    .font(.headline)
                HStack {
                    Slider(
                        value: Binding(
                            get: { Double(monitor.pollingIntervalSeconds) },
                            set: { monitor.setPollingIntervalSeconds(Int($0)) }
                        ),
                        in: 10...10_800,
                        step: 10
                    )
                    Text(formattedPollingInterval)
                        .monospacedDigit()
                        .frame(width: 76, alignment: .trailing)
                }
                HStack {
                    Text("Sekunden:")
                    TextField(
                        "10-10800",
                        value: Binding(
                            get: { monitor.pollingIntervalSeconds },
                            set: { monitor.setPollingIntervalSeconds($0) }
                        ),
                        formatter: pollingIntervalFormatter
                    )
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 80)
                }
                Toggle(
                    isOn: Binding(
                        get: { monitor.wakeForScheduledChecksEnabled },
                        set: { monitor.setWakeForScheduledChecksEnabled($0) }
                    )
                ) {
                    Text("Für geplante Prüfung aufwecken")
                }
                if let wakeSchedulingStatusMessage = monitor.wakeSchedulingStatusMessage {
                    Text(wakeSchedulingStatusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let wakeSchedulingErrorMessage = monitor.wakeSchedulingErrorMessage {
                    Text(wakeSchedulingErrorMessage)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Schwellenwert")
                    .font(.headline)
                HStack {
                    Slider(value: Binding(get: { Double(monitor.threshold) }, set: { monitor.setThreshold(Int($0)) }), in: 1...100, step: 1)
                    Text("\(monitor.threshold)%")
                        .monospacedDigit()
                        .frame(width: 48, alignment: .trailing)
                }
                HStack {
                    Text("Numerisch:")
                    TextField("1–100", value: Binding(get: { monitor.threshold }, set: { monitor.setThreshold($0) }), formatter: numberFormatter)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 80)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Gerätename")
                    .font(.headline)
                TextField("Hostname", text: $monitor.deviceName)
                    .textFieldStyle(.roundedBorder)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Lokale Benachrichtigung")
                    .font(.headline)
                Toggle(isOn: $monitor.localNotificationsEnabled) {
                    Text("Aktivieren")
                }
                Picker("Sound", selection: $monitor.localNotificationSoundName) {
                    ForEach(LocalNotificationSound.allCases) { sound in
                        Text(sound.displayName).tag(sound.rawValue)
                    }
                }
                HStack {
                    Text("Lautstärke")
                    Slider(
                        value: Binding(
                            get: { monitor.localNotificationVolume },
                            set: { monitor.setLocalNotificationVolume($0) }
                        ),
                        in: 0...1,
                        step: 0.05
                    )
                    Text("\(Int(monitor.localNotificationVolume * 100))%")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
                Button("Test lokale Benachrichtigung") { monitor.sendTestLocalNotification() }
                    .disabled(!monitor.localNotificationsEnabled)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Pushover")
                    .font(.headline)
                Toggle(isOn: $monitor.pushoverEnabled) {
                    Text("Aktivieren")
                }
                TextField("User Key", text: $monitor.pushoverUserKey)
                    .textFieldStyle(.roundedBorder)
                    .disabled(!monitor.pushoverEnabled)
                TextField("API Token", text: $monitor.pushoverAPIToken)
                    .textFieldStyle(.roundedBorder)
                    .disabled(!monitor.pushoverEnabled)
                Button("Test Push senden") { monitor.sendTestPushover() }
                    .disabled(!monitor.pushoverEnabled)
            }
        }
    }

    private var displayAwakeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(
                isOn: Binding(
                    get: { monitor.keepDisplayAwakeOnLockEnabled },
                    set: { monitor.setKeepDisplayAwakeOnLockEnabled($0) }
                )
            ) {
                Text("Display beim Sperren wach halten")
            }
            Toggle(
                isOn: Binding(
                    get: { monitor.keepDisplayAwakeOnlyOnACPower },
                    set: { monitor.setKeepDisplayAwakeOnlyOnACPower($0) }
                )
            ) {
                Text("Nur im Netzbetrieb")
            }
            .disabled(!monitor.keepDisplayAwakeOnLockEnabled)
            if let displayAwakeErrorMessage = monitor.displayAwakeErrorMessage {
                Text(displayAwakeErrorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

#if DEBUG
#Preview {
    SettingsView(monitor: BatteryMonitor())
}
#endif
