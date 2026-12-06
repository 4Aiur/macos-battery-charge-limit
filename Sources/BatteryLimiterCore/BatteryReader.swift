// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import IOKit.ps

public struct BatterySnapshot: Equatable, Sendable {
    public let level: Int
    public let isCharging: Bool
    public let isACPower: Bool
    public let at: Date

    public init(level: Int, isCharging: Bool, isACPower: Bool, at: Date = Date()) {
        self.level = level
        self.isCharging = isCharging
        self.isACPower = isACPower
        self.at = at
    }
}

public enum BatteryReader {
    public static func read(now: Date = Date()) -> BatterySnapshot? {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef],
              let first = list.first,
              let description = IOPSGetPowerSourceDescription(snapshot, first)?.takeUnretainedValue() as? [String: Any],
              let level = description["Current Capacity"] as? Int
        else {
            return nil
        }

        return BatterySnapshot(
            level: level,
            isCharging: description["Is Charging"] as? Bool ?? false,
            isACPower: (description["Power Source State"] as? String) == "AC Power",
            at: now
        )
    }
}
