// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

public enum CommandFile {
    public static let dischargePath = "/tmp/bclm_loop.discharge"
    public static let dischargeStopPath = "/tmp/bclm_loop.dischargeStop"

    public static func content(now: Date) -> String {
        String(Int64(now.timeIntervalSince1970.rounded(.down)))
    }

    public static func isFresh(content: String, now: Date, maxAge: Int64 = 12) -> Bool {
        guard let timestamp = Int64(content.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return false
        }
        return timestamp + maxAge >= Int64(now.timeIntervalSince1970.rounded(.down))
    }

    public static func write(path: String, now: Date = Date()) throws {
        try? FileManager.default.removeItem(atPath: path)
        try Data(content(now: now).utf8).write(to: URL(fileURLWithPath: path))
    }
}

public enum DischargeGate: Equatable, Sendable {
    case ok
    case engineNotRunning
    case unsupported
    case notOnAC
    case atOrBelowTarget
}

public enum DischargeStartOutcome: Equatable, Sendable {
    /// The loop is not discharging because the battery already sits at the
    /// target. Normal, not a failure.
    case reachedTarget
    /// The loop is not discharging although there is charge left to remove.
    case notStarted
}

public enum DischargePolicy {
    public static func gate(
        engine: EngineState,
        battery: BatterySnapshot?,
        target: Int?,
        isAdapterConnected: Bool? = nil
    ) -> DischargeGate {
        guard engine.isRunning else { return .engineNotRunning }
        if engine.supportsDischarge == false { return .unsupported }
        guard let battery else { return .notOnAC }
        // The physical adapter state wins: while a discharge is running the
        // system reports "on battery" even though the charger is plugged in.
        let pluggedIn = isAdapterConnected ?? battery.isACPower
        guard pluggedIn else { return .notOnAC }
        guard let target, battery.level > target else { return .atOrBelowTarget }
        return .ok
    }

    /// The loop stops by itself at the target; the GUI mirrors that rule.
    /// AC state is deliberately ignored: CH0J may report battery power.
    public static func shouldAutoStop(level: Int, target: Int) -> Bool {
        level <= target
    }

    /// Why the loop is not discharging after a start request was sent.
    /// Reaching the target is a normal outcome and must never be reported as
    /// "not supported".
    public static func outcomeWhenLoopNotDischarging(level: Int, target: Int) -> DischargeStartOutcome {
        shouldAutoStop(level: level, target: target) ? .reachedTarget : .notStarted
    }
}

public enum DischargeStatus: Equatable, Sendable {
    case off
    case starting
    case confirmed
    case ineffective
    case stopping
    /// The loop stopped by itself because the battery reached the target.
    /// This is a normal outcome, not a failure.
    case reached
}
