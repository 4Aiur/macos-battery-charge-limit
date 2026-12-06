import Foundation

let launchctl = "/bin/launchctl"
let plist = "com.lslqtz.bclm_loop.plist"
let plist_path = "/Library/LaunchDaemons/\(plist)"

struct Preferences: Codable {
    var Label: String
    var RunAtLoad: Bool
    var KeepAlive: Bool
    var ProgramArguments: [String]
}

func persist(_ enable: Bool) -> Bool {
    if isPersistent() && enable {
        return false
    }
    if !isPersistent() && !enable {
        return false
    }

    let process = Process()
    let pipe = Pipe()

    var load: String
    if enable {
        load = "load"
    } else {
        load = "unload"
    }

    process.launchPath = launchctl
    process.arguments = [load, plist_path]
    process.standardOutput = pipe
    process.standardError = pipe

    process.launch()

    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)

    if output != nil && !output!.isEmpty {
        print(output!)
    }
    
    return true
}

func isPersistent() -> Bool {
    let process = Process()

    process.launchPath = launchctl
    // Query the system domain explicitly. `launchctl list` only shows the
    // caller's domain, which may not include root LaunchDaemons. The Label
    // written into the plist is `plist` itself, including the .plist suffix.
    process.arguments = ["print", "system/\(plist)"]
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice

    process.launch()
    process.waitUntilExit()

    return process.terminationStatus == 0
}

func updatePlist(targetBatteryLevel: Int, targetBatteryMargin: Int) -> Bool {
    let preferences =
            Preferences(
                Label: plist,
                RunAtLoad: true,
                KeepAlive: true,
                ProgramArguments: [
                    Bundle.main.executablePath! as String,
                    "loop",
                    String(targetBatteryLevel),
                    String(targetBatteryMargin),
                ]
            )

    let path = URL(fileURLWithPath: plist_path)

    let encoder = PropertyListEncoder()
    encoder.outputFormat = .xml

    do {
        let data = try encoder.encode(preferences)
        try data.write(to: path)
        return true
    } catch {
        print(error)
    }
    
    return false
}

func removePlist() -> Bool {
    do {
        try FileManager.default.removeItem(at: URL(fileURLWithPath: plist_path))
        return true
    } catch {
        print(error)
    }
    
    return false
}
