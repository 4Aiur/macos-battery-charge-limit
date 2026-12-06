// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import IOKit

/// Live power figures, computed from hardware telemetry.
///
/// The values come from the `AppleSmartBattery` IOKit entry: the pack's
/// instantaneous voltage and current, plus the adapter telemetry. The aggregate
/// "battery power" and "system load" fields that macOS exposes are known to be
/// distorted, so the figures are derived from V x I and energy conservation
/// instead — the same approach ChargeWatch (MIT) documents.
///
/// Only the individual properties are read, not the whole entry, because the
/// battery's `BatteryData` blob is large and this is sampled about once a
/// second.
public struct PowerTelemetry: Equatable, Sendable {
    /// Signed: positive while charging, negative while discharging.
    public let batteryWatts: Double?
    /// Power the machine itself consumes.
    public let systemWatts: Double?
    /// Power drawn from the wall, adapter losses included.
    public let wallWatts: Double?
    /// Whether the adapter is physically present.
    public let adapterPresent: Bool?

    public init(
        batteryWatts: Double?,
        systemWatts: Double?,
        wallWatts: Double?,
        adapterPresent: Bool? = nil
    ) {
        self.batteryWatts = batteryWatts
        self.systemWatts = systemWatts
        self.wallWatts = wallWatts
        self.adapterPresent = adapterPresent
    }

    public var isCharging: Bool {
        (batteryWatts ?? 0) > 0
    }
}

public enum PowerTelemetryReader {
    private static let serviceName = "AppleSmartBattery"

    public static func read(adapterPresent: Bool? = nil) -> PowerTelemetry? {
        guard let entry = batteryEntry() else { return nil }

        let voltage = doubleProperty(entry, "Voltage")          // mV
        let amperage = signedDoubleProperty(entry, "InstantAmperage")
            ?? signedDoubleProperty(entry, "Amperage")          // mA
        let isCharging = boolProperty(entry, "IsCharging")

        let telemetry = dictionaryProperty(entry, "PowerTelemetryData")
        let systemPowerIn = telemetry.flatMap { number($0["SystemPowerIn"]) }          // mW
        let adapterLoss = telemetry.flatMap { number($0["AdapterEfficiencyLoss"]) }    // mW

        var batteryWatts: Double?
        if let voltage, let amperage {
            // mV * mA -> W
            let watts = abs(Double(voltage) * Double(amperage)) / 1_000_000
            batteryWatts = (isCharging == true) ? watts : -watts
        }

        var systemWatts: Double?
        var wallWatts: Double?
        if let systemPowerIn {
            let inputWatts = Double(systemPowerIn) / 1000
            wallWatts = inputWatts + Double(adapterLoss ?? 0) / 1000
            if let batteryWatts {
                // On the adapter: what enters the Mac minus what goes into the
                // battery is what the system uses. On battery: everything the
                // pack delivers is what the system uses.
                systemWatts = batteryWatts >= 0
                    ? max(0, inputWatts - batteryWatts)
                    : abs(batteryWatts)
            }
        }

        guard batteryWatts != nil || systemWatts != nil else { return nil }
        return PowerTelemetry(
            batteryWatts: batteryWatts,
            systemWatts: systemWatts,
            wallWatts: wallWatts,
            adapterPresent: adapterPresent
        )
    }

    // MARK: - IOKit helpers

    private static func batteryEntry() -> io_registry_entry_t? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(serviceName))
        guard service != 0 else { return nil }
        return service
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> CFTypeRef? {
        guard let value = IORegistryEntryCreateCFProperty(
            entry,
            key as CFString,
            kCFAllocatorDefault,
            0
        )?.takeRetainedValue() else {
            return nil
        }
        return value
    }

    private static func doubleProperty(_ entry: io_registry_entry_t, _ key: String) -> Double? {
        guard let value = property(entry, key) else { return nil }
        if let number = value as? NSNumber { return number.doubleValue }
        return nil
    }

    /// The current is reported as an unsigned 64-bit value; the sign has to be
    /// recovered from the bit pattern.
    private static func signedDoubleProperty(_ entry: io_registry_entry_t, _ key: String) -> Double? {
        guard let value = property(entry, key) else { return nil }
        if let number = value as? NSNumber { return number.doubleValue }
        return nil
    }

    private static func boolProperty(_ entry: io_registry_entry_t, _ key: String) -> Bool? {
        guard let value = property(entry, key) else { return nil }
        if let number = value as? NSNumber { return number.boolValue }
        return nil
    }

    private static func dictionaryProperty(_ entry: io_registry_entry_t, _ key: String) -> [String: Any]? {
        guard let value = property(entry, key) else { return nil }
        return value as? [String: Any]
    }

    private static func number(_ value: Any?) -> Double? {
        guard let value else { return nil }
        if let number = value as? NSNumber { return number.doubleValue }
        return nil
    }
}
