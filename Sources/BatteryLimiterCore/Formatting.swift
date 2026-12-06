// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

public enum Formatting {
    public static func batterySymbol(level: Int) -> String {
        switch level {
        case ..<25: return "battery.0percent"
        case 25..<50: return "battery.25percent"
        case 50..<75: return "battery.50percent"
        case 75..<100: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    public static func menuBarText(level: Int, discharging: Bool) -> String {
        "\(max(0, level))%" + (discharging ? "↓" : "")
    }
}
