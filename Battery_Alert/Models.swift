// Models.swift
// BatteryGuard
// Datenmodelle und Hilfsformatter

import Foundation

/// Snapshot des aktuellen Batteriezustands, wie ihn `BatteryManager` aus IOKit liest.
struct BatteryState {
    let percentage: Int
    let isOnACPower: Bool
    let isCharging: Bool
}

/// Fehlerfälle der Pushover-Anbindung. Die UI loggt diese aktuell in die Konsole.
enum PushoverError: Error, LocalizedError {
    case invalidConfiguration
    case httpError(status: Int, message: String?)
    case transport(Error)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration:
            return "Pushover-Konfiguration ist unvollständig. Bitte User Key und API Token setzen."
        case .httpError(let status, let message):
            return "Pushover-HTTP-Fehler (Status: \(status))\(message.map { ": \($0)" } ?? "")."
        case .transport(let error):
            return "Pushover-Transportfehler: \(error.localizedDescription)"
        case .invalidResponse:
            return "Pushover hat eine ungültige Antwort zurückgegeben."
        }
    }
}

enum LocalNotificationSound: String, CaseIterable, Identifiable {
    case basso = "Basso"
    case blow = "Blow"
    case bottle = "Bottle"
    case frog = "Frog"
    case funk = "Funk"
    case glass = "Glass"
    case hero = "Hero"
    case morse = "Morse"
    case ping = "Ping"
    case pop = "Pop"
    case purr = "Purr"
    case sosumi = "Sosumi"
    case submarine = "Submarine"
    case tink = "Tink"
    case pingLong = "PingLong"
    case heroLong = "HeroLong"
    case submarineLong = "SubmarineLong"
    case alarmLong = "AlarmLong"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pingLong:
            return "Ping lang"
        case .heroLong:
            return "Hero lang"
        case .submarineLong:
            return "Submarine lang"
        case .alarmLong:
            return "Alarm lang"
        default:
            return rawValue
        }
    }

    var soundSequence: [String] {
        switch self {
        case .pingLong:
            return ["Ping", "Ping", "Ping", "Ping"]
        case .heroLong:
            return ["Hero", "Hero", "Hero"]
        case .submarineLong:
            return ["Submarine", "Submarine", "Submarine"]
        case .alarmLong:
            return ["Sosumi", "Ping", "Sosumi", "Ping", "Sosumi"]
        default:
            return [rawValue]
        }
    }

    /// Verzögerung zwischen Sequenz-Elementen für künstlich längere Alarmprofile.
    var soundDelayNanoseconds: UInt64 {
        switch self {
        case .pingLong:
            return 700_000_000
        case .heroLong, .submarineLong:
            return 1_100_000_000
        case .alarmLong:
            return 800_000_000
        default:
            return 0
        }
    }
}

final class PollingIntervalNumberFormatter: NumberFormatter, @unchecked Sendable {
    override init() {
        super.init()
        self.numberStyle = .none
        self.minimum = 10
        self.maximum = 10_800
        self.generatesDecimalNumbers = false
        self.allowsFloats = false
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }
}

// Integer NumberFormatter für das numerische Textfeld (Schwellenwert)
final class IntegerNumberFormatter: NumberFormatter, @unchecked Sendable {
    override init() {
        super.init()
        self.numberStyle = .none
        self.minimum = 1
        self.maximum = 100
        self.generatesDecimalNumbers = false
        self.allowsFloats = false
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }
}
