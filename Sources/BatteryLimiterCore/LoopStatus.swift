// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

/// Mirror of the JSON snapshot written by bclm_loop to /var/run.
public struct LoopStatus: Equatable, Sendable, Decodable {
    public let version: Int
    public let capabilities: [String]
    public let active: Bool
    public let pid: Int32
    public let operateMode: Int
    public let targetBatteryLevel: Int
    public let targetBatteryMargin: Int
    public let batteryLevel: Int
    public let isCharging: Bool?
    public let isACPower: Bool?
    /// Physical adapter presence, from the SMC `AC-W` key. Stays truthful even
    /// while a forced discharge makes the system report "on battery".
    public let adapterPresent: Bool?
    public let isDischarging: Bool
    public let chargeNow: Bool
    public let supportsDischarge: Bool
    public let updatedAt: Int64

    public var supportsStatus: Bool {
        capabilities.contains("status")
    }

    /// Whether the charger is physically plugged in, preferring the SMC key.
    public func isAdapterConnected(fallback: Bool) -> Bool {
        adapterPresent ?? fallback
    }

    public func isFresh(now: Date = Date(), maxAge: Int64 = 10) -> Bool {
        guard active else { return false }
        return updatedAt + maxAge >= Int64(now.timeIntervalSince1970)
    }
}

public enum StatusReader {
    public static let path = "/var/run/bclm_loop.status.json"

    public static func parse(_ data: Data) -> LoopStatus? {
        try? JSONDecoder().decode(LoopStatus.self, from: data)
    }

    public static func read(at path: String = path) -> LoopStatus? {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        return parse(data)
    }
}
