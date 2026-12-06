// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

/// The charge band, mirroring the decision the vendored `bclm_loop` makes in
/// its main loop.
///
/// The band is a hysteresis: charging is allowed while the battery is below
/// the target, blocked once it reaches the target, and only allowed again
/// after the battery has fallen to `target - margin`. Sitting exactly at the
/// target therefore keeps the limit engaged indefinitely — the margin is what
/// prevents the charger from cycling on and off at the threshold.
public enum ChargeBand {
    public enum Phase: Equatable, Sendable {
        /// Below the lower edge: charging is allowed and expected.
        case charging
        /// Between the lower edge and the target: the limit stays engaged.
        case holding
        /// At or above the target: the limit is engaged, charging is blocked.
        case capped
    }

    /// Whether the charge limit should be engaged.
    ///
    /// `wasEngaged` is the previous state, exactly like the loop's `lastLimit`.
    /// When the adapter is unplugged the limit is released and the hysteresis
    /// state is dropped, so plugging the charger back in charges again as soon
    /// as the battery is below the target.
    public static func shouldEngageLimit(
        level: Int,
        target: Int,
        margin: Int,
        wasEngaged: Bool,
        chargeNow: Bool = false,
        isACPower: Bool = true
    ) -> Bool {
        guard isACPower else { return false }

        let allowCharging = chargeNow
            || (!wasEngaged && level < target)
            || (wasEngaged && level <= (target - margin))
        return !allowCharging
    }

    /// Where the battery currently sits inside the band.
    public static func phase(level: Int, target: Int, margin: Int) -> Phase {
        if level >= target { return .capped }
        if level <= (target - margin) { return .charging }
        return .holding
    }

    /// The level at which charging resumes.
    public static func lowerEdge(target: Int, margin: Int) -> Int {
        max(0, target - margin)
    }
}
