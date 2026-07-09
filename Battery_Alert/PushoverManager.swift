// PushoverManager.swift
// BatteryGuard
// Sendet optionale Push-Nachrichten über die Pushover REST API

import Foundation

final class PushoverManager {
    static let shared = PushoverManager()
    private init() {}

    /// Sendet eine Push-Nachricht, falls Konfiguration vorhanden ist.
    func sendLowBattery(userKey: String, apiToken: String, percentage: Int, deviceName: String) async throws {
        guard !userKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !apiToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PushoverError.invalidConfiguration
        }

        guard let url = URL(string: "https://api.pushover.net/1/messages.json") else {
            throw PushoverError.invalidConfiguration
        }

        // Pushover erwartet klassische Form-Daten statt JSON.
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        let body: [String: String] = [
            "token": apiToken,
            "user": userKey,
            "title": "Batterie niedrig: \(deviceName)",
            "message": "\(deviceName): Der Akkustand ist auf \(percentage)% gefallen.",
            "priority": "0"
        ]
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = body.map { key, value in
            let k = key.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? key
            let v = value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? value
            return "\(k)=\(v)"
        }.sorted().joined(separator: "&").data(using: .utf8)

        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = false
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        let session = URLSession(configuration: config)

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw PushoverError.invalidResponse }
            guard (200..<300).contains(http.statusCode) else {
                let message: String?
                if let text = String(data: data, encoding: .utf8), !text.isEmpty { message = text } else { message = nil }
                throw PushoverError.httpError(status: http.statusCode, message: message)
            }
        } catch {
            // Der Monitor unterscheidet bewusst zwischen API-Antworten und Transportfehlern.
            throw PushoverError.transport(error)
        }
    }
}
