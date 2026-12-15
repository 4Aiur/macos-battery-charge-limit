import ArgumentParser
import Foundation
import IOKit.ps
import IOKit.pwr_mgt
import SystemConfiguration

var defaultTargetBatteryLevel = 80
var defaultBatteryLevelMargin = 5
var targetBatteryLevelRange = [5, 95]
var targetBatteryMarginRange = [2, 30]
var chargeNowFilePath = "/tmp/bclm_loop.chargeNow"
var dischargeFilePath = "/tmp/bclm_loop.discharge"
var dischargeStopFilePath = "/tmp/bclm_loop.dischargeStop"
var chargeNowFileCreationTimeMaxInterval: Int64 = 12
var chargeNow = false
var isDischarging = false
var stopLoop = false

var operateMode = 0
var isMagSafeSupported = false
var forcedDischargeSupported = false
/// Set when the charge limit was engaged just before sleep so that the loop
/// keeps it engaged while the machine is asleep.
var chargePausedForSleep = false
/// Deadline for the pre-sleep charge limit write, in seconds.
let preSleepWriteTimeout: TimeInterval = 3
/// Shared settings written by the menu bar app. The path is resolved against
/// the console user's home directory, because this daemon runs as root.
var daemonPreferencesPath = "\(ConsoleUserHomeDirectory())/Library/Application Support/BatteryLimiter/preferences.json"
let loopStatusFilePath = "/var/run/bclm_loop.status.json"
let firmwareLimit = FirmwareLimit()

/// Home directory of the user logged in at the console. Falls back to the
/// daemon's own home when nobody is logged in.
func ConsoleUserHomeDirectory() -> String {
    var userID: uid_t = 0
    var groupID: gid_t = 0
    if let user = SCDynamicStoreCopyConsoleUser(nil, &userID, &groupID) as String?,
       let home = NSHomeDirectoryForUser(user),
       !home.isEmpty {
        return home
    }
    return NSHomeDirectory()
}

var chwa_key = SMCKit.getKey("CHWA", type: DataTypes.UInt8) // Removed in macOS Sequoia.
var ch0b_key = SMCKit.getKey("CH0B", type: DataTypes.UInt8)
var ch0c_key = SMCKit.getKey("CH0C", type: DataTypes.UInt8)
var ch0i_key = SMCKit.getKey("CH0I", type: DataTypes.UInt8)
var chte_key = SMCKit.getKey("CHTE", type: DataTypes.UInt32) // Added in macOS Tahoe.
var ch0j_key = SMCKit.getKey("CH0J", type: DataTypes.UInt8) // Added in macOS Tahoe.
var aclc_key = SMCKit.getKey("ACLC", type: DataTypes.UInt8)

var chwa_bytes_unlimit: SMCBytes = (
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0)
)
var chwa_bytes_limit: SMCBytes = (
    UInt8(1), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0)
)
var chte_bytes_unlimit: SMCBytes = (
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0)
)
var chte_bytes_limit: SMCBytes = (
    UInt8(1), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0)
)
var ch0x_bytes_unlimit: SMCBytes = (
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0)
)
var ch0x_bytes_limit: SMCBytes = (
    UInt8(2), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0)
)
// 强制放电开关：0 = 恢复正常供电，1 = 断开适配器改用电池供电。
var ch0i_bytes_charge: SMCBytes = (
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0)
)
var ch0i_bytes_discharge: SMCBytes = (
    UInt8(1), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0)
)
var ch0j_bytes_charge: SMCBytes = (
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0)
)
var ch0j_bytes_discharge: SMCBytes = (
    UInt8(1), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0)
)
var aclc_bytes_green: SMCBytes = (
    UInt8(3), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0)
)
var aclc_bytes_red: SMCBytes = (
    UInt8(4), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0)
)
var aclc_bytes_disable: SMCBytes = (
    UInt8(1), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0)
)
var aclc_bytes_unknown: SMCBytes = (
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
    UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0)
)

func CheckPermission() throws {
    guard getuid() == 0 else {
        throw ValidationError("Must run as root.")
    }
}

func CheckPlatform() throws {
    #if arch(x86_64)
        throw ValidationError("Only support Apple Silicon.")
    #endif
}

func CheckTargetBatteryLevel(targetBatteryLevel: Int) throws {
    guard targetBatteryLevel >= targetBatteryLevelRange[0] && targetBatteryLevel <= targetBatteryLevelRange[1] else {
        throw ValidationError("Value must be between \(targetBatteryLevelRange[0]) and \(targetBatteryLevelRange[1]).")
    }
}

func CheckTargetBatteryMargin(targetBatteryLevel: Int, targetBatteryMargin: Int) throws {
    guard targetBatteryMargin >= targetBatteryMarginRange[0] && targetBatteryMargin <= targetBatteryMarginRange[1] else {
        throw ValidationError("Value must be between \(targetBatteryMarginRange[0]) and \(targetBatteryMarginRange[1]).")
    }

    guard (targetBatteryLevel - targetBatteryMargin) >= targetBatteryLevelRange[0] else {
        throw ValidationError("The value (\(targetBatteryLevel)-\(targetBatteryMargin)) must be greater than or equal to \(targetBatteryLevelRange[0]).")
    }
}

/// Physical adapter presence from the SMC `AC-W` key. The system state flips to
/// "on battery" while a forced discharge detaches the adapter, so this key is
/// the only reliable answer to "is the charger plugged in".
func ReadAdapterPresent() -> Bool? {
    let key = SMCKit.getKey("AC-W", type: DataTypes.UInt8)
    guard let data = try? SMCKit.readData(key) else { return nil }
    return data.0 != 0
}

func GetCurrentTimestamp() -> Int64 {
    return Int64(ceil(Date().timeIntervalSince1970))
}

/// Writes the charge control key for the current operate mode.
/// `status == true` allows charging, `false` holds the battery at the limit.
func WriteChargeControl(status: Bool) throws {
    if operateMode == 10 {
        if status {
            try SMCKit.writeData(chwa_key, data: chwa_bytes_unlimit)
        } else {
            try SMCKit.writeData(chwa_key, data: chwa_bytes_limit)
        }
        return
    }

    if operateMode == 1 {
        if status {
            try SMCKit.writeData(chte_key, data: chte_bytes_unlimit)
        } else {
            try SMCKit.writeData(chte_key, data: chte_bytes_limit)
        }
        return
    }

    if status {
        try SMCKit.writeData(ch0b_key, data: ch0x_bytes_unlimit)
        try SMCKit.writeData(ch0c_key, data: ch0x_bytes_unlimit)
    } else {
        try SMCKit.writeData(ch0b_key, data: ch0x_bytes_limit)
        try SMCKit.writeData(ch0c_key, data: ch0x_bytes_limit)
    }
}

/// Reads the settings the menu bar app writes for the daemon.
func ReadStopChargingBeforeSleep() -> Bool {
    guard let data = FileManager.default.contents(atPath: daemonPreferencesPath),
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let enabled = object["stopChargingBeforeSleep"] as? Bool
    else {
        return false
    }
    return enabled
}

/// Sleep and wake notifications for the charging policy.
func SetupPowerNotifications() {
    let notifications = PowerNotifications.shared
    notifications.onWillSleep = {
        // A sleeping process cannot write to the SMC, so the charging limit has
        // to be engaged in the grace window before the machine goes to sleep.
        guard ReadStopChargingBeforeSleep() else { return }
        guard operateMode == 0 || operateMode == 1 else { return }
        guard !chargeNow else { return }

        let finished = DispatchSemaphore(value: 0)
        var paused = false
        DispatchQueue.global(qos: .userInitiated).async {
            defer { finished.signal() }
            do {
                try SMCKit.open()
                defer { SMCKit.close() }
                try WriteChargeControl(status: false)
                paused = true
                print("Sleeping soon: charging stopped to keep the charge limit.")
            } catch {
                print("Could not stop charging before sleep: \(error)")
            }
        }

        // macOS waits up to 30 s for the acknowledgement, so the write has to
        // stay bounded.
        if finished.wait(timeout: .now() + preSleepWriteTimeout) == .timedOut {
            print("Pre-sleep charge limit write passed \(preSleepWriteTimeout)s; letting the system sleep.")
            return
        }
        if paused { chargePausedForSleep = true }
    }
    notifications.onWake = {
        if chargePausedForSleep {
            chargePausedForSleep = false
            print("Woke up: the charge limit is back under control.")
        }
    }
    notifications.register()
}

/// World-readable snapshot for GUI front-ends. Never used for control, and
/// never allowed to affect the loop's outcome.
struct LoopStatus: Codable {
    var version: Int
    var capabilities: [String]
    var active: Bool
    var pid: Int32
    var operateMode: Int
    var targetBatteryLevel: Int
    var targetBatteryMargin: Int
    var batteryLevel: Int
    var isCharging: Bool?
    var isACPower: Bool?
    /// Physical adapter presence, read from the SMC `AC-W` key. Unlike the
    /// system state this is not affected by the charge-control logic, so it
    /// stays truthful while a forced discharge detaches the adapter.
    var adapterPresent: Bool?
    var isDischarging: Bool
    var chargeNow: Bool
    var supportsDischarge: Bool
    var updatedAt: Int64
}

func WriteLoopStatus(active: Bool, batteryLevel: Int, isCharging: Bool?, isACPower: Bool?, targetBatteryLevel: Int, targetBatteryMargin: Int) {
    let status = LoopStatus(
        version: 1,
        capabilities: ["discharge", "status"],
        active: active,
        pid: getpid(),
        operateMode: operateMode,
        targetBatteryLevel: targetBatteryLevel,
        targetBatteryMargin: targetBatteryMargin,
        batteryLevel: batteryLevel,
        isCharging: isCharging,
        isACPower: isACPower,
        adapterPresent: ReadAdapterPresent(),
        isDischarging: isDischarging,
        chargeNow: chargeNow,
        supportsDischarge: forcedDischargeSupported,
        updatedAt: GetCurrentTimestamp()
    )

    do {
        let data = try JSONEncoder().encode(status)
        try data.write(to: URL(fileURLWithPath: loopStatusFilePath), options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: loopStatusFilePath)
    } catch {
        // Status is diagnostic only.
    }
}

/// Reads a one-shot command file and removes it. The file content is the
/// creation timestamp; a stale file (older than the accepted interval) is
/// ignored so a crashed command cannot trigger later.
func ConsumeCommandFile(_ path: String) -> Bool {
    do {
        let content = try String(contentsOfFile: path, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        try FileManager.default.removeItem(atPath: path)

        let timestamp = Int64(content)
        let currentTimestamp = GetCurrentTimestamp()
        if timestamp != nil && (timestamp! + chargeNowFileCreationTimeMaxInterval) >= currentTimestamp {
            return true
        }

        print("Bad command file content. (file: \(path), content: \(content), timestamp: \(timestamp != nil ? String(timestamp!) : "nil"), currentTimestamp: \(String(currentTimestamp)))")
    } catch {
        let realError = error as NSError
        if realError.code != NSFileReadNoSuchFileError {
            print(realError.localizedDescription)
        }
    }

    return false
}

func CheckChargeNowFile() -> Bool {
    return ConsumeCommandFile(chargeNowFilePath)
}

func CheckDischargeFile() -> Bool {
    return ConsumeCommandFile(dischargeFilePath)
}

func CheckDischargeStopFile() -> Bool {
    return ConsumeCommandFile(dischargeStopFilePath)
}

func SetChargeNowFile(status: Bool) -> Bool {
    try? FileManager.default.removeItem(atPath: chargeNowFilePath)

    if !status || FileManager.default.createFile(atPath: chargeNowFilePath, contents: String(GetCurrentTimestamp()).data(using: .utf8)) {
        return true
    }
    
    return false
}

func AllowChargeNow(status: Bool) -> Bool {
    if !chargeNow && status {
        chargeNow = true
    } else if chargeNow && !status {
        chargeNow = false
    } else {
        return false
    }

    return true
}

func AllowDischarging(status: Bool) -> Bool {
    if !isDischarging && status {
        isDischarging = true
    } else if isDischarging && !status {
        isDischarging = false
    } else {
        return false
    }

    return true
}

func SetDischargeFile(path: String, status: Bool) -> Bool {
    try? FileManager.default.removeItem(atPath: path)

    if !status || FileManager.default.createFile(atPath: path, contents: String(GetCurrentTimestamp()).data(using: .utf8)) {
        return true
    }

    return false
}

struct BCLMLoop: ParsableCommand {
    static let configuration = CommandConfiguration(
            commandName: "bclm_loop",
            abstract: "Battery Charge Level Max Loop (BCLM_Loop) Utility.",
            version: "1.0b9",
            subcommands: [Loop.self, ChargeNow.self, Discharge.self, Persist.self, Unpersist.self])

    struct Loop: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Loop bclm on target battery level. (Default: \(defaultTargetBatteryLevel)%)")
        
        @Argument(help: "The value to set (\(targetBatteryLevelRange[0])-\(targetBatteryLevelRange[1])). Legacy CHWA firmware limits require \(defaultTargetBatteryLevel).")
        var targetBatteryLevel: Int = defaultTargetBatteryLevel

        @Argument(help: "The margin below the target (\(targetBatteryMarginRange[0])-\(targetBatteryMarginRange[1])). Legacy CHWA firmware limits require \(defaultBatteryLevelMargin).")
        var targetBatteryMargin: Int = defaultBatteryLevelMargin

        func validate() throws {
            try CheckPermission()
            try CheckPlatform()
            try CheckTargetBatteryLevel(targetBatteryLevel: targetBatteryLevel)
            try CheckTargetBatteryMargin(targetBatteryLevel: targetBatteryLevel, targetBatteryMargin: targetBatteryMargin)
        }

        func CheckFirmwareSupport() throws -> Bool {
            // A register with unexpected metadata belongs to a different firmware
            // interface, not to the charge-limit one. Skip the firmware path
            // instead of failing, so the legacy and software paths still work.
            let metadataMismatch = FirmwareLimitRegister.firstMetadataMismatch { register in
                try? SMCKit.keyInformation(register.key.code)
            }
            if let register = metadataMismatch {
                print("Firmware charge limits unavailable: unexpected SMC metadata for \(register.rawValue).")
            } else {
                do {
                    try firmwareLimit.probe()
                    operateMode = 11
                    return true
                } catch is SMCKit.SMCError {
                    // Missing or inaccessible bf* keys: keep the legacy selection.
                }
            }

            if targetBatteryLevel != defaultTargetBatteryLevel || targetBatteryMargin != defaultBatteryLevelMargin {
                return false
            }

            if #available(macOS 14.8.1, *) {
                return false
            }

            do {
                _ = try SMCKit.readData(chwa_key)
            } catch {
                return false
            }

            operateMode = 10
            return true
        }

        func GetSoftwareOperateMode() throws -> Int {
            if #available(macOS 15.8, *) {
                for (mode, keys) in [(1, [chte_key]), (0, [ch0b_key, ch0c_key])] {
                    if keys.allSatisfy({ key in
                        guard let info = try? SMCKit.keyInformation(key.code), info == key.info else { return false }
                        return (try? SMCKit.readData(key)) != nil
                    }) { return mode }
                }
                throw ValidationError("No accessible bf* or legacy charge-control interface is available on this Mac.")
            }

            if #available(macOS 15.7, *) {
                return 1
            }

            if #available(macOS 14.8.1, *) {
                if #unavailable(macOS 15.0) {
                    return 1
                }
            }

            do {
                _ = try SMCKit.readData(ch0b_key)
                _ = try SMCKit.readData(ch0c_key)
            } catch {
                return 1
            }

            return 0
        }

        func CheckMagSafeSupport() -> Bool {
            do {
                _ = try SMCKit.readData(aclc_key)
            } catch {
                return false
            }

            return true
        }

        func AllowCharging(status: Bool) throws {
            try WriteChargeControl(status: status)
        }

        /// The key that disconnects the adapter so the battery drains while
        /// plugged in. CH0J is the macOS Tahoe key; CH0I is the older one.
        private var dischargeKey: SMCKey? {
            if (try? SMCKit.readData(ch0j_key)) != nil { return ch0j_key }
            if (try? SMCKit.readData(ch0i_key)) != nil { return ch0i_key }
            return nil
        }

        func ForceDischarging(status: Bool) throws {
            if operateMode == 10 || operateMode == 11 {
                return
            }

            guard let key = dischargeKey else {
                throw ValidationError("Forced discharge is not supported on this Mac (neither CH0J nor CH0I is available).")
            }

            let isTahoeKey = key.code == ch0j_key.code
            if status {
                try SMCKit.writeData(key, data: isTahoeKey ? ch0j_bytes_discharge : ch0i_bytes_discharge)
            } else {
                try SMCKit.writeData(key, data: isTahoeKey ? ch0j_bytes_charge : ch0i_bytes_charge)
            }
        }

        func ChangeMagSafeLED(color: String) throws {
            if !isMagSafeSupported {
                return
            }
            
            switch color {
            case "Green":
                try SMCKit.writeData(aclc_key, data: aclc_bytes_green)
                break
            case "Red":
                try SMCKit.writeData(aclc_key, data: aclc_bytes_red)
                break
            case "Disable":
                try SMCKit.writeData(aclc_key, data: aclc_bytes_disable)
                break
            case "Unknown": fallthrough
            default:
                try SMCKit.writeData(aclc_key, data: aclc_bytes_unknown)
                break
            }
        }
        
        func run() throws {
            print("bclm_loop has started...")

            var pmStatus : IOReturn? = nil
            var assertionID = IOPMAssertionID(0)
            let reasonForActivity = "bclm_loop - Prevent sleep before charging limit is reached."
            let maxTryCount = 3
            var lastLimit = false
            var lastLimitCheckCount = 0
            var lastDischarging = false
            var lastACPower : Bool? = nil
            var lastCharging : Bool? = nil
            var lastChargingCheckCount = 0
            
            do {
                try SMCKit.open()
                print("SMC has opened!")
                
                if try CheckFirmwareSupport() {
                    print("Use firmware-based battery level limits, operateMode: \(operateMode).")
                    if operateMode == 11 {
                        try firmwareLimit.restore()
                        print("Firmware range: \(targetBatteryLevel - targetBatteryMargin)%–\(targetBatteryLevel)%. Firmware may use battery power above the limit while plugged in.")
                    }
                } else {
                    operateMode = try GetSoftwareOperateMode()
                    print("Use software-based battery level limits, operateMode: \(operateMode).")
                }

                // Clear a forced discharge left behind by a previous crash or
                // forced termination. Firmware modes do not use the switch.
                if operateMode != 10 && operateMode != 11 {
                    do {
                        try ForceDischarging(status: false)
                        forcedDischargeSupported = true
                        print("Forced discharging has been reset.")
                    } catch {
                        forcedDischargeSupported = false
                        print("Forced discharging reset skipped: \(error)")
                    }
                }
                
                if CheckMagSafeSupport() {
                    isMagSafeSupported = true
                    print("Enabled MagSafe control.")
                } else {
                    isMagSafeSupported = false
                    print("Disabled MagSafe control.")
                }
                
                SMCKit.close()
                print("SMC has closed!")
            } catch {
                SMCKit.close()
                throw error
            }

            // Handle termination in every mode so the cleanup below always runs;
            // launchctl unload sends SIGTERM even in software modes.
            // Sleep and wake notifications, used by the "stop charging before
            // sleep" policy.
            SetupPowerNotifications()

            let oldTerm = signal(SIGTERM) { _ in stopLoop = true }
            let oldInt = signal(SIGINT) { _ in stopLoop = true }
            defer {
                signal(SIGTERM, oldTerm)
                signal(SIGINT, oldInt)
            }
            signal(SIGUSR1) { _ in
                _ = AllowChargeNow(status: true)
                print("Received SIGUSR1 signal, enabled chargeNow.")
            }

            var loopError: Error?
            while !stopLoop {
                let snapshot = IOPSCopyPowerSourcesInfo().takeRetainedValue()
                let sources = IOPSCopyPowerSourcesList(snapshot).takeRetainedValue() as Array
                guard !sources.isEmpty else {
                    loopError = ValidationError("Battery state unavailable.")
                    break
                }
                let chargeState = sources[0]["Power Source State"] as? String
                let isACPower : Bool? = (chargeState == "AC Power") ? true : (chargeState == "Battery Power" ? false : nil)
                let isCharging = sources[0]["Is Charging"] as? Bool
                let currentBattLevelInt = Int((sources[0]["Current Capacity"] as? Int) ?? -1)
                //let maxBattLevelInt = Int((sources[0]["Max Capacity"] as? Int) ?? -1)

                // Avoid failure by repeating maxTryCount times, and avoid opening SMC each time to affect performance.
                var needLimit = true

                if operateMode == 11 {
                    guard chargeState != nil && currentBattLevelInt >= 0 && currentBattLevelInt <= 100 && isCharging != nil else {
                        loopError = ValidationError("Battery state unavailable.")
                        break
                    }
                    if chargeNow && (currentBattLevelInt >= 100 || sources[0]["Is Charged"] as? Bool == true) {
                        _ = AllowChargeNow(status: false)
                        print("Battery is fully charged, disabled chargeNow.")
                    }
                }

                // CH0J detaches the adapter, and the system may then report
                // battery power. Stop/target handling must keep working in
                // that state, so it is deliberately outside the AC check.
                // Stop requests are consumed even if battery state is missing.
                if CheckDischargeFile() {
                    if isACPower == true {
                        _ = AllowDischarging(status: true)
                        print("Detect discharge file, enabled forced discharging.")
                    } else {
                        print("Ignored discharge request: AC power is disconnected.")
                    }
                }
                if CheckDischargeStopFile() {
                    _ = AllowDischarging(status: false)
                    print("Detect dischargeStop file, disabled forced discharging.")
                }

                if chargeState != nil && currentBattLevelInt >= 0 {
                    // Forced discharging drains the battery down to the target level.
                    if isDischarging && currentBattLevelInt <= targetBatteryLevel {
                        _ = AllowDischarging(status: false)
                        print("Battery reached target level \(targetBatteryLevel)%, disabled forced discharging.")
                    }

                    if isACPower == true {
                        if CheckChargeNowFile() {
                            _ = AllowChargeNow(status: true)
                            print("Detect chargeNow file, enabled chargeNow.")
                        }
                        // If already in battery level limit, some margin (targetBatteryMargin) is required to release the battery level limit.
                        if chargeNow || (!lastLimit && currentBattLevelInt < targetBatteryLevel) || (lastLimit && currentBattLevelInt <= (targetBatteryLevel - targetBatteryMargin)) {
                            needLimit = false
                        }
                    } else {
                        // Software modes: without the adapter there is nothing
                        // to limit, and the hysteresis state must not carry over
                        // to the next plug-in. Releasing the limit here makes
                        // plugging the charger back in charge again as soon as
                        // the battery is below the target, instead of waiting
                        // for the margin to be reached. Firmware modes keep
                        // their band, the firmware owns it.
                        if operateMode != 11 {
                            needLimit = false
                        }
                        if chargeNow {
                            _ = AllowChargeNow(status: false)
                            print("AC power is disconnected, disabled chargeNow.")
                        }
                    }
                }
                // While the machine is asleep the limit has to stay engaged, no
                // matter what the battery level says.
                if chargePausedForSleep && !chargeNow {
                    needLimit = true
                }

                if lastLimit != needLimit {
                    print("Limit status will be changed. (Current: \(String(needLimit)), Last: \(String(lastLimit)))")

                    lastLimit = needLimit
                    lastLimitCheckCount = 1
                } else {
                    lastLimitCheckCount += 1
                }

                if isACPower != nil && lastACPower != isACPower {
                    lastACPower = isACPower
                    lastCharging = nil
                }

                if lastCharging != isCharging {
                    var isChargingStr = "nil"
                    if isCharging != nil {
                        isChargingStr = String(isCharging!)
                    }
                    var lastChargingStr = "nil"
                    if lastCharging != nil {
                        lastChargingStr = String(lastCharging!)
                    }
                    print("Charging status has changed! (Current: \(isChargingStr), Last: \(lastChargingStr))")
                    
                    lastCharging = isCharging
                    lastChargingCheckCount = 1
                } else if isCharging != nil {
                    lastChargingCheckCount += 1
                }

                // If each function has been repeated maxTryCount times, skip check.
                if operateMode == 11 {
                    do {
                        try SMCKit.open()
                        defer { SMCKit.close() }
                        if try firmwareLimit.apply(target: targetBatteryLevel, margin: targetBatteryMargin, enabled: !chargeNow) {
                            print("Firmware limit status has changed! (\(chargeNow ? "Unlimit" : "\(targetBatteryLevel - targetBatteryMargin)%–\(targetBatteryLevel)%"))")
                        }
                        if lastChargingCheckCount <= maxTryCount {
                            try ChangeMagSafeLED(color: isCharging == true ? "Red" : "Green")
                        }
                    } catch {
                        loopError = error
                        break
                    }
                } else if lastLimitCheckCount <= maxTryCount || lastChargingCheckCount <= maxTryCount || lastDischarging != isDischarging {
                    do {
                        try SMCKit.open()
                        print("SMC has opened!")

                        // Change charging status (If current charging status is known).
                        if needLimit == true  {
                            try AllowCharging(status: false)
                            print("Limit status has changed! (Limit)")
                        } else if needLimit == false {
                            try AllowCharging(status: true)
                            print("Limit status has changed! (Unlimit)")
                        }

                        if ShouldPreventSleep(isACPower: isACPower, isDischarging: isDischarging, needLimit: needLimit) {
                            if pmStatus == nil {
                                pmStatus = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventSystemSleep as CFString, UInt32(kIOPMAssertionLevelOn), reasonForActivity as CFString, &assertionID)
                                if pmStatus != kIOReturnSuccess {
                                    pmStatus = nil
                                    assertionID = IOPMAssertionID(0)
                                    print("Failed to prevent sleep.")
                                }
                            }
                        } else if pmStatus != nil && IOPMAssertionRelease(assertionID) == kIOReturnSuccess {
                            pmStatus = nil
                            assertionID = IOPMAssertionID(0)
                        }

                        // Forced discharging disconnects the adapter so the battery drains.
                        if lastDischarging != isDischarging {
                            try ForceDischarging(status: isDischarging)
                            print("Forced discharging status has changed! (\(isDischarging ? "Discharging" : "Charge"))")
                            lastDischarging = isDischarging
                        }

                        // Change MagSafe LED status.
                        if isMagSafeSupported {
                            if isCharging == false {
                                try ChangeMagSafeLED(color: "Green")
                                print("MagSafe LED status has changed! (Full)")
                            } else if isCharging == true {
                                try ChangeMagSafeLED(color: "Red")
                                print("MagSafe LED status has changed! (Charging)")
                            } else {
                                try ChangeMagSafeLED(color: "Unknown")
                                print("MagSafe LED status has changed! (Unknown)")
                            }
                        }
                        
                        SMCKit.close()
                        print("SMC has closed!")
                    } catch {
                        print(error)
                    }
                }

                WriteLoopStatus(active: true, batteryLevel: currentBattLevelInt, isCharging: isCharging, isACPower: isACPower, targetBatteryLevel: targetBatteryLevel, targetBatteryMargin: targetBatteryMargin)
                // Service the run loop so the sleep and wake notifications can
                // be delivered, then wait for the next poll.
                CFRunLoopRunInMode(CFRunLoopMode.defaultMode, 2.0, false)
            }

            if operateMode == 11 {
                do {
                    try SMCKit.open()
                    defer { SMCKit.close() }
                    try firmwareLimit.restore()
                } catch {
                    throw ValidationError("\(loopError.map { $0.localizedDescription + " " } ?? "")Firmware limit restoration failed: \(error.localizedDescription)")
                }
            }
            if isDischarging {
                do {
                    try SMCKit.open()
                    defer { SMCKit.close() }
                    try ForceDischarging(status: false)
                    _ = AllowDischarging(status: false)
                } catch {
                    let message = "\(loopError.map { $0.localizedDescription + " " } ?? "")Forced discharging restoration failed: \(error.localizedDescription)"
                    if loopError == nil { loopError = ValidationError(message) }
                    print(message)
                }
            }
            // A stopped loop must not leave the software charge limit engaged,
            // otherwise the Mac stays plugged in without charging.
            if operateMode == 0 || operateMode == 1 {
                do {
                    try SMCKit.open()
                    defer { SMCKit.close() }
                    try AllowCharging(status: true)
                    print("Charging limit has been restored.")
                } catch {
                    let message = "Charging limit restoration failed: \(error.localizedDescription)"
                    if loopError == nil { loopError = ValidationError(message) }
                    print(message)
                }
            }
            WriteLoopStatus(active: false, batteryLevel: -1, isCharging: nil, isACPower: nil, targetBatteryLevel: targetBatteryLevel, targetBatteryMargin: targetBatteryMargin)
            if let error = loopError { throw error }
        }
    }

    struct ChargeNow: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "chargeNow",
            abstract: "Send a command to bclm_loop to fully charge now. (Only available if bclm_loop is running and currently charging)")

        func validate() throws {
            try CheckPlatform()
        }

        func run() {
            if SetChargeNowFile(status: true) {
                print("The command has been sent. If bclm_loop is running and currently charging, it should respond quickly.")
            }
        }
    }

    struct Discharge: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "discharge",
            abstract: "Send a command to bclm_loop to force the battery to discharge while plugged in, down to the target battery level. (Only available if bclm_loop is running)")

        @Argument(help: "Set 'stop' to end forced discharging.")
        var action: String = "start"

        func validate() throws {
            try CheckPlatform()
            if action != "start" && action != "stop" {
                throw ValidationError("The action must be either 'start' or 'stop'.")
            }
        }

        func run() {
            let path = action == "stop" ? dischargeStopFilePath : dischargeFilePath
            if SetDischargeFile(path: path, status: true) {
                let message = action == "stop"
                    ? "The command has been sent. If bclm_loop is running, it should stop forced discharging quickly."
                    : "The command has been sent. If bclm_loop is running, it should start forced discharging quickly."
                print(message)
            }
        }
    }

    struct Persist: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Persists bclm loop service.")
        
        @Argument(help: "The value to set (\(targetBatteryLevelRange[0])-\(targetBatteryLevelRange[1])). Legacy CHWA firmware limits require \(defaultTargetBatteryLevel).")
        var targetBatteryLevel: Int = defaultTargetBatteryLevel
    
        @Argument(help: "The margin below the target (\(targetBatteryMarginRange[0])-\(targetBatteryMarginRange[1])). Legacy CHWA firmware limits require \(defaultBatteryLevelMargin).")
        var targetBatteryMargin: Int = defaultBatteryLevelMargin

        func validate() throws {
            try CheckPermission()
            try CheckPlatform()
            try CheckTargetBatteryLevel(targetBatteryLevel: targetBatteryLevel)
            try CheckTargetBatteryMargin(targetBatteryLevel: targetBatteryLevel, targetBatteryMargin: targetBatteryMargin)
        }

        func run() {
            if persist(false) {
                print("Already persisting! Re-persist...\n")
                _ = removePlist()
            }

            if updatePlist(targetBatteryLevel: targetBatteryLevel, targetBatteryMargin: targetBatteryMargin) && persist(true) {
                print("Success!")
            }
        }
    }

    struct Unpersist: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Unpersists bclm loop service.")

        func validate() throws {
            try CheckPermission()
            try CheckPlatform()
        }

        func run() {
            if !persist(false) {
                fputs("Already not persisting!\n", stderr)
            }

            if removePlist() {
                print("Success!")
            }
        }
    }
}

BCLMLoop.main()
