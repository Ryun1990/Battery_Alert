// BatteryManager.swift
// BatteryGuard
// Liest Batteriestatus über IOKit und liefert Power-Change-Callbacks

import Foundation
import IOKit.ps

/// Verwaltet den Zugriff auf den Batteriestatus und liefert Updates bei Änderungen der Stromquelle.
final class BatteryManager {
    typealias PowerChangeHandler = (BatteryState) -> Void

    private var runLoopSource: CFRunLoopSource?
    private var powerChangeHandler: PowerChangeHandler?

    init(powerChangeHandler: PowerChangeHandler? = nil) {
        self.powerChangeHandler = powerChangeHandler
        setupPowerSourceChangeNotifications()
    }

    deinit {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }

    /// Liefert den aktuellen Batteriestatus als Snapshot.
    static func currentBatteryState() -> BatteryState {
        let snapshot = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let psList = IOPSCopyPowerSourcesList(snapshot).takeRetainedValue() as Array

        // Standardwerte, falls nichts gefunden wird
        var percentage: Int = 100
        var isCharging = false

        for ps in psList {
            guard let dict = IOPSGetPowerSourceDescription(snapshot, ps)?.takeUnretainedValue() as? [String: Any] else { continue }
            if let type = dict[kIOPSTypeKey as String] as? String, type == kIOPSInternalBatteryType {
                let current = (dict[kIOPSCurrentCapacityKey as String] as? Int) ?? 0
                let max = (dict[kIOPSMaxCapacityKey as String] as? Int) ?? 1
                if max > 0 {
                    percentage = Int((Double(current) / Double(max)) * 100.0)
                }
                if let charging = dict[kIOPSIsChargingKey as String] as? Bool {
                    isCharging = charging
                }
                break
            }
        }

        let providingType = IOPSGetProvidingPowerSourceType(snapshot)?.takeRetainedValue() as String?
        let isOnAC = (providingType == kIOPSACPowerValue)
        return BatteryState(percentage: percentage, isOnACPower: isOnAC, isCharging: isCharging)
    }

    // MARK: - Private

    private func setupPowerSourceChangeNotifications() {
        // Callback wird aufgerufen, wenn sich die Stromquelle ändert (z.B. Netzteil an/ab).
        let callback: IOPowerSourceCallbackType = { context in
            if let context = context {
                let me = Unmanaged<BatteryManager>.fromOpaque(context).takeUnretainedValue()
                let state = BatteryManager.currentBatteryState()
                me.powerChangeHandler?(state)
            }
        }
        let context = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        if let source = IOPSNotificationCreateRunLoopSource(callback, context)?.takeRetainedValue() {
            self.runLoopSource = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }
}
