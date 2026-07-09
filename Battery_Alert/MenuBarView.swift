// MenuBarView.swift
// BatteryGuard
// Menüleisten-Menü mit Statusanzeige und Einstellungen

import SwiftUI
import AppKit

struct MenuBarView: View {
    @ObservedObject var monitor: BatteryMonitor

    private var statusColor: Color {
        if monitor.isAlarmActive { return .red }
        return monitor.currentState.isOnACPower ? .green : .orange
    }

    private var statusText: String {
        if monitor.isAlarmActive { return "Alarm aktiv" }
        return monitor.currentState.isOnACPower ? "Netzbetrieb" : (monitor.currentState.isCharging ? "Lädt" : "Akkubetrieb")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle()
                    .fill(statusColor)
                    .frame(width: 10, height: 10)
                Text(statusText)
                    .font(.subheadline)
                Spacer()
                Text("\(monitor.currentState.percentage)%")
                    .monospacedDigit()
                    .font(.headline)
            }
            .padding(.bottom, 4)

            SettingsView(monitor: monitor)

            Divider()
            Button("Beenden") { NSApplication.shared.terminate(nil) }
        }
        .padding(8)
    }
}

#if DEBUG
#Preview {
    MenuBarView(monitor: BatteryMonitor())
}
#endif
