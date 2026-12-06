// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

public struct EngineState: Equatable, Sendable {
    public let binaryPath: String?
    public let persistent: Bool
    public let pid: Int?
    public let target: Int?
    public let margin: Int?
    public let plistExists: Bool
    public let supportsDischarge: Bool?
    public let operateMode: Int?
    public let installedBinary: String?

    public init(
        binaryPath: String?,
        persistent: Bool,
        pid: Int?,
        target: Int?,
        margin: Int?,
        plistExists: Bool,
        supportsDischarge: Bool? = nil,
        operateMode: Int? = nil,
        installedBinary: String? = nil
    ) {
        self.binaryPath = binaryPath
        self.persistent = persistent
        self.pid = pid
        self.target = target
        self.margin = margin
        self.plistExists = plistExists
        self.supportsDischarge = supportsDischarge
        self.operateMode = operateMode
        self.installedBinary = installedBinary
    }

    public static let empty = EngineState(
        binaryPath: nil, persistent: false, pid: nil, target: nil, margin: nil, plistExists: false
    )

    public var isRunning: Bool {
        persistent && pid != nil
    }
}

public enum EngineController {
    // Upstream `persist.swift` writes Label = `com.lslqtz.bclm_loop.plist`
    // (the .plist suffix is part of the label), so launchctl lookups must use
    // that exact string.
    public static let label = "com.lslqtz.bclm_loop.plist"
    public static let plistPath = "/Library/LaunchDaemons/com.lslqtz.bclm_loop.plist"

    public static func parseProgramArguments(_ arguments: [String]) -> (target: Int, margin: Int)? {
        guard let loopIndex = arguments.firstIndex(of: "loop"),
              arguments.count >= loopIndex + 3,
              let target = Int(arguments[loopIndex + 1]),
              let margin = Int(arguments[loopIndex + 2])
        else {
            return nil
        }
        return (target, margin)
    }

    public static func readTarget(fromPlist data: Data) -> (target: Int, margin: Int)? {
        guard let arguments = readProgramArguments(fromPlist: data) else { return nil }
        return parseProgramArguments(arguments)
    }

    public static func readProgramArguments(fromPlist data: Data) -> [String]? {
        guard let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dictionary = object as? [String: Any],
              let arguments = dictionary["ProgramArguments"] as? [String]
        else {
            return nil
        }
        return arguments
    }

    /// The copy shipped inside Battery Limiter.app/Contents/Resources.
    public static var embeddedBinaryPath: String? {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("bclm_loop"),
              FileManager.default.isExecutableFile(atPath: url.path)
        else {
            return nil
        }
        return url.path
    }

    public static func parseLaunchctlPrint(_ text: String, exitCode: Int32) -> (persistent: Bool, pid: Int?) {
        guard exitCode == 0 else { return (false, nil) }

        var pid: Int?
        for rawLine in text.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("pid = ") {
                pid = Int(line.dropFirst("pid = ".count))
            }
        }
        // A loaded job can legitimately be "not running" while launchd waits
        // to restart it; existence of the job is what matters here.
        return (true, pid)
    }

    public static func detectBinary() -> String? {
        let fileManager = FileManager.default
        var candidates: [String] = []
        if let embedded = embeddedBinaryPath {
            candidates.append(embedded)
        }
        candidates.append(contentsOf: [
            "/usr/local/bin/bclm_loop",
            "/opt/homebrew/bin/bclm_loop",
        ])
        return candidates.first { fileManager.isExecutableFile(atPath: $0) }
    }

    public static func probeDischargeSupport(binary: String) -> Bool {
        guard let result = try? Shell.run(binary, arguments: ["discharge", "--help"]) else {
            return false
        }
        return result.exitCode == 0 && result.stdout.contains("discharge")
    }

    /// Whether the panel should warn that the daemon runs a different copy of
    /// the app than the one that is open.
    ///
    /// `snapshot` is set while rendering documentation images: the warning
    /// depends on where the app bundle happens to live, so showing it would
    /// make the published screenshots depend on the machine that produced them.
    public static func shouldWarnAboutBinaryMismatch(
        installed: String?,
        current: String?,
        persistent: Bool,
        snapshot: Bool
    ) -> Bool {
        guard !snapshot, persistent, let installed, let current else { return false }
        return installed != current
    }

    /// Reads the launchd job state. Spawns `launchctl`, so callers should cache
    /// the result rather than calling it in a tight loop.
    public static func launchctlState() -> (persistent: Bool, pid: Int?)? {
        guard let result = try? Shell.run("/bin/launchctl", arguments: ["print", "system/\(label)"]) else {
            return nil
        }
        return parseLaunchctlPrint(result.stdout, exitCode: result.exitCode)
    }

    public static func state(
        binaryPath: String?,
        status: LoopStatus? = nil,
        statusIsFresh: Bool? = nil,
        launchctl: (persistent: Bool, pid: Int?)? = nil,
        plistPath: String = EngineController.plistPath
    ) -> EngineState {
        let fileManager = FileManager.default
        let plistExists = fileManager.fileExists(atPath: plistPath)

        var plistTarget: Int?
        var plistMargin: Int?
        var installedBinary: String?
        if let data = fileManager.contents(atPath: plistPath),
           let arguments = readProgramArguments(fromPlist: data) {
            installedBinary = arguments.first
            if let parsed = parseProgramArguments(arguments) {
                plistTarget = parsed.target
                plistMargin = parsed.margin
            }
        }

        let printed = launchctl ?? launchctlState() ?? (false, nil)

        let fresh = statusIsFresh ?? (status?.isFresh() ?? false)
        let liveStatus = fresh ? status : nil

        return EngineState(
            binaryPath: binaryPath,
            persistent: printed.persistent,
            pid: printed.pid ?? liveStatus.map { Int($0.pid) },
            target: liveStatus?.targetBatteryLevel ?? plistTarget,
            margin: liveStatus?.targetBatteryMargin ?? plistMargin,
            plistExists: plistExists,
            supportsDischarge: liveStatus?.supportsDischarge,
            operateMode: liveStatus?.operateMode,
            installedBinary: installedBinary
        )
    }

    /// The shell command that installs the daemon. It also links the bundled
    /// CLI into /usr/local/bin so `sudo bclm_loop …` works for power users —
    /// the app runs this with administrator rights anyway.
    public static func persistCommand(
        binary: String,
        target: Int,
        margin: Int,
        installCLI: Bool = true
    ) -> String {
        var command = "\(Shell.shellQuote(binary)) persist \(target) \(margin)"
        if installCLI {
            command += " && mkdir -p /usr/local/bin"
            command += " && ln -sf \(Shell.shellQuote(binary)) /usr/local/bin/bclm_loop"
        }
        return command
    }

    public static func persist(binary: String, target: Int, margin: Int) throws -> CommandResult {
        try Shell.runAdmin(shellCommand: persistCommand(binary: binary, target: target, margin: margin))
    }

    /// Removes the /usr/local/bin/bclm_loop link.
    public static func removeCLILinkCommand() -> String {
        "rm -f /usr/local/bin/bclm_loop"
    }

    public static func unpersist(binary: String) throws -> CommandResult {
        try Shell.runAdmin(shellCommand: "\(Shell.shellQuote(binary)) unpersist")
    }

    /// Removes the daemon even when its binary has moved away.
    public static func forceRemove() throws -> CommandResult {
        try Shell.runAdmin(
            shellCommand: "/bin/launchctl bootout system/\(label) 2>/dev/null; /bin/rm -f \(Shell.shellQuote(plistPath))"
        )
    }
}
