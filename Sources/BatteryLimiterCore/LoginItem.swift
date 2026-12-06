// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

/// A per-user login item that starts the menu bar app at login.
///
/// A LaunchAgent is used instead of `SMAppService.mainApp` because the app is
/// ad-hoc signed and may live outside /Applications; a LaunchAgent works from
/// any path and needs no code signing or entitlements. The agent is also
/// visible in *System Settings → General → Login Items*.
public enum LoginItem {
    public static let label = "local.bclmcontrol"

    public static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    /// Whether the login item is installed.
    public static var isInstalled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    /// Whether the agent is currently loaded in this login session.
    public static var isLoaded: Bool {
        guard let result = try? Shell.run("/bin/launchctl", arguments: ["print", "gui/\(uid)/\(label)"]) else {
            return false
        }
        return result.exitCode == 0
    }

    /// The app path the installed item points at, if any.
    public static var installedAppPath: String? {
        guard let data = FileManager.default.contents(atPath: plistURL.path),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let arguments = plist["ProgramArguments"] as? [String]
        else {
            return nil
        }
        // ["…/open", "<app path>"]
        return arguments.last
    }

    /// Whether the installed item still points at an app that exists.
    public static var isStale: Bool {
        isStale(path: installedAppPath)
    }

    /// Pure check, so it can be tested without touching the real login item.
    public static func isStale(path: String?) -> Bool {
        guard let path else { return false }
        return !FileManager.default.fileExists(atPath: path)
    }

    /// Installs (or refreshes) the login item for the given app bundle.
    @discardableResult
    public static func install(appPath: String) throws -> Bool {
        let plist: [String: Any] = [
            "Label": label,
            // `open` launches the bundle through LaunchServices, so the app
            // comes up as a normal GUI app instead of a bare executable.
            "ProgramArguments": ["/usr/bin/open", appPath],
            "RunAtLoad": true,
            "KeepAlive": false,
            "ProcessType": "Interactive",
        ]

        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        let directory = plistURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: plistURL, options: .atomic)

        // Load it now as well, so the toggle reports the truth immediately.
        _ = try? Shell.run("/bin/launchctl", arguments: ["bootout", "gui/\(uid)/\(label)"])
        let bootstrap = try? Shell.run(
            "/bin/launchctl",
            arguments: ["bootstrap", "gui/\(uid)", plistURL.path]
        )
        return bootstrap?.exitCode == 0
    }

    /// Removes the login item.
    @discardableResult
    public static func uninstall() -> Bool {
        _ = try? Shell.run("/bin/launchctl", arguments: ["bootout", "gui/\(uid)/\(label)"])
        try? FileManager.default.removeItem(at: plistURL)
        return !isInstalled
    }

    private static var uid: String {
        String(getuid())
    }
}
