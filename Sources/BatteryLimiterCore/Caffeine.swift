// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

public enum CaffeineMode: String, CaseIterable, Sendable {
    /// -i: prevent user-idle system sleep. Display may turn off.
    case idle
    /// -di: keep the display on *and* prevent user-idle system sleep.
    case display

    public var flags: String {
        switch self {
        case .idle: return "-i"
        case .display: return "-di"
        }
    }

    /// Chinese label, kept for reference; the UI uses `localizedLabel`.
    public var label: String {
        switch self {
        case .idle: return "防挂断"
        case .display: return "屏幕常亮"
        }
    }

    /// Chinese description, kept for reference; the UI uses `localizedDetail`.
    public var detail: String {
        switch self {
        case .idle:
            return "后台下载/编译继续；屏幕会自动熄灭；合盖仍会睡。"
        case .display:
            return "屏幕保持常亮，整机也不因空闲休眠；合盖仍会睡，较费电。"
        }
    }

    /// Localized label for the picker.
    public var localizedLabel: String {
        switch self {
        case .idle: return L10n.t("caffeine.mode.idle")
        case .display: return L10n.t("caffeine.mode.display")
        }
    }

    /// Localized explanation shown under the picker.
    public var localizedDetail: String {
        switch self {
        case .idle: return L10n.t("caffeine.detail.idle")
        case .display: return L10n.t("caffeine.detail.display")
        }
    }
}

public enum CaffeineDuration: Equatable, Hashable, Sendable {
    case forever
    case minutes(Int)

    public var seconds: Int? {
        switch self {
        case .forever: return nil
        case .minutes(let minutes): return minutes * 60
        }
    }

    /// Chinese label, kept for reference; the UI uses `localizedLabel`.
    public var label: String {
        switch self {
        case .forever: return "一直"
        case .minutes(let minutes):
            switch minutes {
            case 60: return "1 小时"
            case 120: return "2 小时"
            default: return "\(minutes) 分钟"
            }
        }
    }

    /// Localized label for the picker.
    public var localizedLabel: String {
        switch self {
        case .forever: return L10n.t("caffeine.duration.forever")
        case .minutes(let minutes):
            switch minutes {
            case 60: return L10n.t("caffeine.duration.hours1")
            case 120: return L10n.t("caffeine.duration.hours2")
            default: return L10n.t("caffeine.duration.minutes", minutes)
            }
        }
    }

    public static let presets: [CaffeineDuration] = [.forever, .minutes(30), .minutes(60), .minutes(120)]
}

public enum CaffeineCommand {
    public static func arguments(mode: CaffeineMode, duration: CaffeineDuration, guiPID: Int32) -> [String] {
        var arguments = [mode.flags, "-w", String(guiPID)]
        if let seconds = duration.seconds {
            arguments += ["-t", String(seconds)]
        }
        return arguments
    }
}
