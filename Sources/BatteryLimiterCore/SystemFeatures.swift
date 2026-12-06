// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

/// macOS version facts that decide what the app should tell the user.
public enum SystemFeatures {
    /// macOS 26.4 ships Apple's own charge limit setting (*System Settings →
    /// Battery*). It covers the same ground as the charge limit here, without
    /// a root daemon, so the app points people at it instead of pretending it
    /// is the better option.
    ///
    /// Compared numerically rather than with `#available`, because the SDK this
    /// project builds against may be older than 26.4.
    public static var systemChargeLimitAvailable: Bool {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        if version.majorVersion > 26 { return true }
        if version.majorVersion == 26 && version.minorVersion >= 4 { return true }
        return false
    }

    public static var systemVersionString: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }
}
