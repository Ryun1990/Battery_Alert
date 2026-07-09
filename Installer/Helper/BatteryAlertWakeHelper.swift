// BatteryAlertWakeHelper.swift
// Root LaunchDaemon helper for scheduling macOS wake events.

import Darwin
import Foundation
import IOKit.pwr_mgt

private let socketPath = "/var/run/battery-alert-helper.sock"
private let verificationTolerance: TimeInterval = 180

// Geplantes Aufwecken benötigt Root-Rechte. Die Menüleisten-App spricht diesen
// Helper daher über einen lokalen Unix-Domain-Socket an, statt selbst privilegiert
// laufen zu müssen.
private func scheduleWake(timestamp: TimeInterval, owner: String) -> IOReturn {
    let result = IOPMSchedulePowerEvent(Date(timeIntervalSince1970: timestamp) as CFDate, owner as CFString, kIOPMAutoWake as CFString)
    guard result == kIOReturnSuccess else { return result }
    return hasScheduledWake(timestamp: timestamp, owner: owner) ? kIOReturnSuccess : kIOReturnNotFound
}

private func cancelWake(timestamp: TimeInterval, owner: String) -> IOReturn {
    IOPMCancelScheduledPowerEvent(Date(timeIntervalSince1970: timestamp) as CFDate, owner as CFString, kIOPMAutoWake as CFString)
}

private func hasScheduledWake(timestamp: TimeInterval, owner: String) -> Bool {
    guard let events = IOPMCopyScheduledPowerEvents()?.takeRetainedValue() as? [[String: Any]] else {
        return false
    }

    return events.contains { event in
        guard let date = event[kIOPMPowerEventTimeKey] as? Date,
              let appName = event[kIOPMPowerEventAppNameKey] as? String,
              let eventType = event[kIOPMPowerEventTypeKey] as? String else {
            return false
        }

        let isExpectedOwner = appName == owner
        let isExpectedType = eventType == kIOPMAutoWake
        let isExpectedTime = abs(date.timeIntervalSince1970 - timestamp) <= verificationTolerance
        return isExpectedOwner && isExpectedType && isExpectedTime
    }
}

private func handle(command: String) -> String {
    // Protokoll: "SCHEDULE <unixTimestamp> <owner>" oder "CANCEL <unixTimestamp> <owner>".
    let parts = command.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ", maxSplits: 2).map(String.init)
    guard parts.count == 3, let timestamp = TimeInterval(parts[1]) else {
        return "ERROR \(kIOReturnBadArgument)"
    }

    let action = parts[0]
    let owner = parts[2]
    let result: IOReturn

    switch action {
    case "SCHEDULE":
        result = scheduleWake(timestamp: timestamp, owner: owner)
    case "CANCEL":
        result = cancelWake(timestamp: timestamp, owner: owner)
    default:
        result = kIOReturnBadArgument
    }

    return result == kIOReturnSuccess ? "OK" : "ERROR \(result)"
}

private func runServer() throws {
    unlink(socketPath)

    let server = socket(AF_UNIX, SOCK_STREAM, 0)
    guard server >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
    defer {
        close(server)
        unlink(socketPath)
    }

    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let maxPathLength = MemoryLayout.size(ofValue: address.sun_path)
    guard socketPath.utf8.count < maxPathLength else { throw POSIXError(.ENAMETOOLONG) }

    withUnsafeMutablePointer(to: &address.sun_path) { pointer in
        pointer.withMemoryRebound(to: CChar.self, capacity: maxPathLength) { buffer in
            _ = socketPath.withCString { source in
                strncpy(buffer, source, maxPathLength - 1)
            }
        }
    }

    let bindResult = withUnsafePointer(to: &address) { pointer in
        pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
            bind(server, socketAddress, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    guard bindResult == 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }

    // Die App läuft im Benutzerkontext; der Socket ist deshalb für lokale Clients schreibbar.
    chmod(socketPath, 0o666)
    guard listen(server, 8) == 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }

    while true {
        let client = accept(server, nil, nil)
        guard client >= 0 else { continue }

        var buffer = [CChar](repeating: 0, count: 512)
        let count = read(client, &buffer, buffer.count - 1)
        let response: String
        if count > 0 {
            response = handle(command: String(cString: buffer))
        } else {
            response = "ERROR \(kIOReturnError)"
        }

        _ = response.withCString { bytes in
            write(client, bytes, strlen(bytes))
        }
        _ = "\n".withCString { bytes in
            write(client, bytes, strlen(bytes))
        }
        close(client)
    }
}

do {
    try runServer()
} catch {
    FileHandle.standardError.write(Data("BatteryAlertWakeHelper failed: \(error)\n".utf8))
    exit(1)
}
