// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

public enum CatAnimationMode: String, CaseIterable, Sendable {
    case always
    case discharging
    case charging
    case never

    /// Chinese label, kept for reference; the UI uses `localizedLabel`.
    public var label: String {
        switch self {
        case .always: return "一直动"
        case .discharging: return "仅放电时"
        case .charging: return "仅充电时"
        case .never: return "不动"
        }
    }

    /// Localized label for the picker.
    public var localizedLabel: String {
        switch self {
        case .always: return L10n.t("icon.mode.always")
        case .discharging: return L10n.t("icon.mode.discharging")
        case .charging: return L10n.t("icon.mode.charging")
        case .never: return L10n.t("icon.mode.never")
        }
    }

    public func shouldAnimate(isCharging: Bool, isDischarging: Bool) -> Bool {
        switch self {
        case .always: return true
        case .discharging: return isDischarging
        case .charging: return isCharging
        case .never: return false
        }
    }
}
