// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import IOKit

/// Battery wear figures, read from the `AppleSmartBattery` IOKit entry.
/// No privileges are required.
public struct BatteryHealth: Equatable, Sendable {
    public let cycleCount: Int
    /// Full-charge capacity today, in mAh.
    public let maxCapacitymAh: Int
    /// Capacity the pack was built with, in mAh.
    public let designCapacitymAh: Int
    public let temperatureCelsius: Double?

    public init(
        cycleCount: Int,
        maxCapacitymAh: Int,
        designCapacitymAh: Int,
        temperatureCelsius: Double? = nil
    ) {
        self.cycleCount = cycleCount
        self.maxCapacitymAh = maxCapacitymAh
        self.designCapacitymAh = designCapacitymAh
        self.temperatureCelsius = temperatureCelsius
    }

    /// Full-charge capacity as a percentage of the design capacity.
    public var healthPercent: Int? {
        guard designCapacitymAh > 0, maxCapacitymAh > 0 else { return nil }
        return Int((Double(maxCapacitymAh) / Double(designCapacitymAh) * 100).rounded())
    }
}

public enum BatteryHealthReader {
    public static func read() -> BatteryHealth? {
        let service = IOServiceGetMatchingService(
            kIOMainPortDefault,
            IOServiceMatching("AppleSmartBattery")
        )
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        var properties: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dictionary = properties?.takeRetainedValue() as? [String: Any]
        else {
            return nil
        }
        return parse(dictionary)
    }

    /// Pure parsing, so it can be tested without hardware.
    public static func parse(_ properties: [String: Any]) -> BatteryHealth? {
        let batteryData = properties["BatteryData"] as? [String: Any]

        func integer(_ key: String) -> Int? {
            if let value = properties[key] as? NSNumber { return value.intValue }
            if let value = batteryData?[key] as? NSNumber { return value.intValue }
            return nil
        }

        guard let cycleCount = integer("CycleCount") else { return nil }

        // `MaxCapacity` is a percentage on current macOS, so the raw mAh value
        // is the only usable one for a health ratio.
        let design = integer("DesignCapacity") ?? 0
        let maxCapacity = integer("AppleRawMaxCapacity")
            ?? integer("NominalChargeCapacity")
            ?? 0

        var temperature: Double?
        if let raw = integer("Temperature"), raw > 0 {
            // Reported in hundredths of a degree Celsius.
            temperature = Double(raw) / 100
        }

        return BatteryHealth(
            cycleCount: cycleCount,
            maxCapacitymAh: maxCapacity,
            designCapacitymAh: design,
            temperatureCelsius: temperature
        )
    }
}
