// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import SystemConfiguration

/// Home directory of the user logged in at the console.
public func ConsoleUserHomeDirectory() -> String {
    var userID: uid_t = 0
    var groupID: gid_t = 0
    if let user = SCDynamicStoreCopyConsoleUser(nil, &userID, &groupID) as String?,
       let home = NSHomeDirectoryForUser(user),
       !home.isEmpty {
        return home
    }
    return NSHomeDirectory()
}

/// Settings the menu bar app shares with the root daemon.
///
/// The file lives in the user's home so that both the unprivileged app and the
/// root daemon can read and write it.
public struct DaemonPreferences: Codable, Equatable, Sendable {
    /// Stop charging shortly before the Mac sleeps, so a closed lid cannot push
    /// the battery past the limit while nobody is watching.
    public var stopChargingBeforeSleep: Bool

    public init(stopChargingBeforeSleep: Bool = false) {
        self.stopChargingBeforeSleep = stopChargingBeforeSleep
    }

    public static var directoryURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/BatteryLimiter", isDirectory: true)
    }

    public static var fileURL: URL {
        directoryURL.appendingPathComponent("preferences.json")
    }

    /// The daemon runs as root and resolves the console user's home, so the
    /// path has to match what the daemon looks for.
    public static var daemonFileURL: URL {
        URL(fileURLWithPath: "\(ConsoleUserHomeDirectory())/Library/Application Support/BatteryLimiter/preferences.json")
    }

    public static func load(from url: URL = DaemonPreferences.daemonFileURL) -> DaemonPreferences {
        guard let data = try? Data(contentsOf: url),
              let preferences = try? JSONDecoder().decode(DaemonPreferences.self, from: data)
        else {
            return DaemonPreferences()
        }
        return preferences
    }

    public func save(to url: URL = DaemonPreferences.daemonFileURL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(self)
        try data.write(to: url, options: .atomic)
    }
}
