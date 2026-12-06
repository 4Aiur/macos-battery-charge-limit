// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import AppKit
import Foundation
import BatteryLimiterCore

var failures = 0
func check(_ condition: Bool, _ name: String) {
    if condition {
        print("ok   \(name)")
    } else {
        failures += 1
        print("FAIL \(name)")
    }
}

// Formatting
check(Formatting.batterySymbol(level: 0) == "battery.0percent", "symbol 0")
check(Formatting.batterySymbol(level: 63) == "battery.50percent", "symbol 63")
check(Formatting.batterySymbol(level: 100) == "battery.100percent", "symbol 100")
check(Formatting.menuBarText(level: 63, discharging: false) == "63%", "text normal")
check(Formatting.menuBarText(level: 63, discharging: true) == "63%↓", "text discharging")

// Menu bar cat
let catFrames = CatRenderer.frames(style: .run)
let catBoundFrames = CatRenderer.frames(style: .bound)
let catCanvas = NSSize(width: 24, height: 21)
check(catFrames.count == CatRenderer.frameCount, "cat frame count")
check(catFrames.allSatisfy { $0.size == catCanvas }, "cat frame size")
check(catFrames.allSatisfy { $0.isTemplate }, "cat frames are template images")
check(catBoundFrames.count == CatRenderer.frameCount, "cat bound frame count")
check(catBoundFrames.allSatisfy { $0.isTemplate && $0.size == catCanvas }, "cat bound frames")
let catStanding = CatRenderer.standing()
check(catStanding.size == catCanvas && catStanding.isTemplate, "cat standing pose")

// Alignment with the other menu bar icons: 16pt tall ink, centred in the canvas.
if let ink = CatRenderer.inkBounds(of: catStanding) {
    check(abs(ink.height - CatRenderer.targetInkHeight) < 0.3, "cat ink height matches menu bar icons")
    check(abs(ink.midX - catCanvas.width / 2) < 0.3, "cat ink centred horizontally")
    check(abs(ink.midY - catCanvas.height / 2) < 0.3, "cat ink centred vertically")
} else {
    check(false, "cat ink height matches menu bar icons")
    check(false, "cat ink centred horizontally")
    check(false, "cat ink centred vertically")
}

// Animated frames must stay inside the canvas (no clipping).
for (name, frames) in [("run", catFrames), ("bound", catBoundFrames)] {
    var inside = true
    for frame in frames {
        guard let ink = CatRenderer.inkBounds(of: frame) else { continue }
        if ink.minX < 0 || ink.minY < 0
            || ink.maxX > catCanvas.width || ink.maxY > catCanvas.height {
            inside = false
        }
    }
    check(inside, "cat \(name) frames stay inside the canvas")
}

// Icon drawing API (used by the app icon generator)
let iconSide: CGFloat = 256
if let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(iconSide), pixelsHigh: Int(iconSide),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
), let graphics = NSGraphicsContext(bitmapImageRep: rep) {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphics
    graphics.cgContext.clear(CGRect(x: 0, y: 0, width: iconSide, height: iconSide))
    CatRenderer.drawStanding(in: graphics.cgContext, in: CGRect(x: 20, y: 20, width: iconSide - 40, height: iconSide - 40), color: CGColor(gray: 1, alpha: 1))
    NSGraphicsContext.restoreGraphicsState()
    let img = NSImage(size: NSSize(width: iconSide, height: iconSide))
    img.addRepresentation(rep)
    if let bounds = CatRenderer.inkBounds(of: img) {
        check(bounds.width > 80 && bounds.height > 80, "icon: standing cat draws at size")
        check(abs(bounds.midX - iconSide / 2) < 10, "icon: cat centred horizontally")
        check(abs(bounds.midY - iconSide / 2) < 15, "icon: cat centred vertically")
    } else {
        check(false, "icon: standing cat draws at size")
        check(false, "icon: cat centred horizontally")
        check(false, "icon: cat centred vertically")
    }
} else {
    check(false, "icon: bitmap context")
}

check(CatAnimationMode.always.shouldAnimate(isCharging: false, isDischarging: false), "icon always")
check(CatAnimationMode.discharging.shouldAnimate(isCharging: false, isDischarging: true), "icon discharging on")
check(!CatAnimationMode.discharging.shouldAnimate(isCharging: true, isDischarging: false), "icon discharging off")
check(CatAnimationMode.charging.shouldAnimate(isCharging: true, isDischarging: false), "icon charging on")
check(!CatAnimationMode.charging.shouldAnimate(isCharging: false, isDischarging: true), "icon charging off")
check(!CatAnimationMode.never.shouldAnimate(isCharging: true, isDischarging: true), "icon never")

// The CLI command the app runs with administrator rights
let persistCommand = EngineController.persistCommand(
    binary: "/Applications/Battery Limiter.app/Contents/Resources/bclm_loop",
    target: 80,
    margin: 30
)
check(persistCommand.contains("persist 80 30"), "cli: persist command")
check(persistCommand.contains("/usr/local/bin/bclm_loop"), "cli: link installed")
check(
    !EngineController.persistCommand(binary: "/x/bclm_loop", target: 65, margin: 5, installCLI: false)
        .contains("usr/local/bin"),
    "cli: link optional"
)

// Daemon preferences (shared with the root daemon)
let preferencesURL = URL(fileURLWithPath: NSTemporaryDirectory())
    .appendingPathComponent("bclm-prefs-\(UUID().uuidString).json")
var preferences = DaemonPreferences()
preferences.stopChargingBeforeSleep = true
check((try? preferences.save(to: preferencesURL)) != nil, "prefs: saved")
check(DaemonPreferences.load(from: preferencesURL).stopChargingBeforeSleep, "prefs: round trip")
preferences.stopChargingBeforeSleep = false
try? preferences.save(to: preferencesURL)
check(DaemonPreferences.load(from: preferencesURL).stopChargingBeforeSleep == false, "prefs: updated")
check(DaemonPreferences.load(from: preferencesURL.appendingPathComponent("missing.json")).stopChargingBeforeSleep == false, "prefs: default when missing")
try? FileManager.default.removeItem(at: preferencesURL)

// Login item
check(LoginItem.label == "local.bclmcontrol", "login: label")
check(LoginItem.plistURL.path.hasSuffix("Library/LaunchAgents/local.bclmcontrol.plist"), "login: plist path")
check(LoginItem.isStale(path: nil) == false, "login: no path is not stale")
check(LoginItem.isStale(path: "/definitely/not/here.app") == true, "login: missing path is stale")
check(
    LoginItem.isStale(path: NSTemporaryDirectory()) == false,
    "login: existing path is not stale"
)

// Power telemetry
check(PowerTelemetryReader.read() != nil, "power: telemetry available")
check(
    PowerTelemetryReader.read()?.batteryWatts.map { abs($0) < 200 } ?? false,
    "power: battery watts in a sane range"
)

// Localization
check(L10n.allKeys.count > 40, "l10n: key count")
check(
    L10n.keys(in: .english) == L10n.keys(in: .simplifiedChinese),
    "l10n: both languages have the same keys"
)
for key in L10n.allKeys.sorted() {
    let english = L10n.string(key, in: .english) ?? ""
    let chinese = L10n.string(key, in: .simplifiedChinese) ?? ""
    check(!english.isEmpty, "l10n en non-empty: \(key)")
    check(!chinese.isEmpty, "l10n zh non-empty: \(key)")
}
check(AppLanguage.system.resolved(preferredLanguages: ["zh-Hans-CN"]) == .simplifiedChinese, "l10n: zh system → chinese")
check(AppLanguage.system.resolved(preferredLanguages: ["en-US", "zh-Hans"]) == .english, "l10n: en system → english")
check(AppLanguage.system.resolved(preferredLanguages: ["de-DE", "fr-FR"]) == .english, "l10n: other system → english fallback")
check(AppLanguage.english.resolved(preferredLanguages: ["zh-Hans"]) == .english, "l10n: explicit choice wins")

// System features
check(!SystemFeatures.systemVersionString.isEmpty, "system: version string")
check(
    SystemFeatures.systemChargeLimitAvailable
        == (ProcessInfo.processInfo.operatingSystemVersion.majorVersion > 26
            || (ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 26
                && ProcessInfo.processInfo.operatingSystemVersion.minorVersion >= 4)),
    "system: charge limit availability matches the OS version"
)

// Battery health parsing (values captured from this machine's ioreg output)
let healthFixture: [String: Any] = [
    "CycleCount": 148,
    "AppleRawMaxCapacity": 7891,
    "DesignCapacity": 8694,
    "MaxCapacity": 100,
    "Temperature": 3058,
    "BatteryData": ["CycleCount": 148],
]
let parsedHealth = BatteryHealthReader.parse(healthFixture)
check(parsedHealth?.cycleCount == 148, "health: cycle count")
check(parsedHealth?.maxCapacitymAh == 7891, "health: max capacity")
check(parsedHealth?.designCapacitymAh == 8694, "health: design capacity")
check(parsedHealth?.healthPercent == 91, "health: percent")
check(abs((parsedHealth?.temperatureCelsius ?? 0) - 30.58) < 0.01, "health: temperature")
check(BatteryHealthReader.parse([:]) == nil, "health: empty dictionary")
check(
    BatteryHealthReader.parse(["CycleCount": 5, "AppleRawMaxCapacity": 0, "DesignCapacity": 0])?.healthPercent == nil,
    "health: no ratio without capacities"
)

// Loop status
let statusJSON = """
{"version":1,"capabilities":["discharge","status"],"active":true,"pid":812,
"operateMode":1,"targetBatteryLevel":40,"targetBatteryMargin":5,"batteryLevel":63,
"isCharging":false,"isACPower":true,"isDischarging":false,"chargeNow":false,
"supportsDischarge":true,"updatedAt":1700000000}
"""
let parsedStatus = StatusReader.parse(Data(statusJSON.utf8))
check(parsedStatus != nil, "status parses")
check(parsedStatus?.targetBatteryLevel == 40, "status target")
check(parsedStatus?.supportsStatus == true, "status capability")
check(parsedStatus?.isFresh(now: Date(timeIntervalSince1970: 1_700_000_005)) == true, "status fresh")
check(parsedStatus?.isFresh(now: Date(timeIntervalSince1970: 1_700_000_020)) == false, "status stale")
check(StatusReader.parse(Data("{}".utf8)) == nil, "status bad json")

// Engine parsing
check(EngineController.parseProgramArguments(["/usr/local/bin/bclm_loop", "loop", "40", "5"])?.target == 40, "plist args target")
check(EngineController.parseProgramArguments(["/x/bclm_loop", "loop", "40", "5"])?.margin == 5, "plist args margin")
check(EngineController.parseProgramArguments(["/x/bclm_loop", "loop"]) == nil, "plist args short")
check(EngineController.parseProgramArguments(["/x/bclm_loop", "persist", "40", "5"]) == nil, "plist args not loop")

let plistFixture: [String: Any] = ["ProgramArguments": ["/usr/local/bin/bclm_loop", "loop", "40", "5"]]
if let plistData = try? PropertyListSerialization.data(fromPropertyList: plistFixture, format: .xml, options: 0) {
    check(EngineController.readTarget(fromPlist: plistData)?.target == 40, "read plist target")
    check(EngineController.readTarget(fromPlist: plistData)?.margin == 5, "read plist margin")
    check(EngineController.readProgramArguments(fromPlist: plistData)?.first == "/usr/local/bin/bclm_loop", "read plist program")
} else {
    check(false, "read plist target")
    check(false, "read plist margin")
}

let printRunning = "system/com.lslqtz.bclm_loop = {\n\tstate = running\n\tpid = 812\n}"
let running = EngineController.parseLaunchctlPrint(printRunning, exitCode: 0)
check(running.persistent && running.pid == 812, "launchctl running")
let printStopped = "system/com.lslqtz.bclm_loop = {\n\tstate = not running\n}"
let stopped = EngineController.parseLaunchctlPrint(printStopped, exitCode: 0)
check(stopped.persistent && stopped.pid == nil, "launchctl stopped")
let missing = EngineController.parseLaunchctlPrint("Could not find service", exitCode: 113)
check(!missing.persistent && missing.pid == nil, "launchctl missing")

// Engine path warning
let installedBinary = "/Applications/Battery Limiter.app/Contents/Resources/bclm_loop"
let sameBinary = "/Applications/Battery Limiter.app/Contents/Resources/bclm_loop"
let otherBinary = "/Users/someone/dist/Battery Limiter.app/Contents/Resources/bclm_loop"
check(
    !EngineController.shouldWarnAboutBinaryMismatch(
        installed: installedBinary, current: sameBinary, persistent: true, snapshot: false
    ),
    "engine: same binary does not warn"
)
check(
    EngineController.shouldWarnAboutBinaryMismatch(
        installed: installedBinary, current: otherBinary, persistent: true, snapshot: false
    ),
    "engine: other binary warns"
)
check(
    !EngineController.shouldWarnAboutBinaryMismatch(
        installed: installedBinary, current: otherBinary, persistent: false, snapshot: false
    ),
    "engine: stopped engine does not warn"
)
check(
    !EngineController.shouldWarnAboutBinaryMismatch(
        installed: nil, current: otherBinary, persistent: true, snapshot: false
    ),
    "engine: unknown installed binary does not warn"
)
check(
    !EngineController.shouldWarnAboutBinaryMismatch(
        installed: installedBinary, current: otherBinary, persistent: true, snapshot: true
    ),
    "engine: snapshot suppresses path warning"
)

check(
    Shell.applescriptAdminCommand("/usr/local/bin/bclm_loop persist 40 5")
        == "do shell script \"/usr/local/bin/bclm_loop persist 40 5\" with administrator privileges",
    "applescript plain"
)
check(
    Shell.applescriptAdminCommand("echo \"x\"")
        == "do shell script \"echo \\\"x\\\"\" with administrator privileges",
    "applescript escape"
)
check(Shell.shellQuote("/tmp/a b/c'd") == "'/tmp/a b/c'\\''d'", "shell quote")
check(
    Shell.isUserCancelled(CommandResult(stdout: "", stderr: "execution error: User canceled. (-128)", exitCode: 1)),
    "cancel detect"
)
check(!Shell.isUserCancelled(CommandResult(stdout: "", stderr: "Permission denied", exitCode: 1)), "not cancel")

// Command file
let now = Date(timeIntervalSince1970: 1_700_000_000)
check(CommandFile.content(now: now) == "1700000000", "epoch content")
check(CommandFile.isFresh(content: "1700000000", now: now.addingTimeInterval(12)), "fresh 12s")
check(!CommandFile.isFresh(content: "1700000000", now: now.addingTimeInterval(13)), "stale 13s")
check(!CommandFile.isFresh(content: "junk", now: now), "junk stale")

// Discharge policy
let engineUp = EngineState(binaryPath: "/x", persistent: true, pid: 1, target: 40, margin: 5, plistExists: true)
let engineDown = EngineState(binaryPath: "/x", persistent: false, pid: nil, target: 40, margin: 5, plistExists: true)
let engineUnsupported = EngineState(binaryPath: "/x", persistent: true, pid: 1, target: 40, margin: 5, plistExists: true, supportsDischarge: false)
let ac = BatterySnapshot(level: 60, isCharging: false, isACPower: true, at: now)
let low = BatterySnapshot(level: 40, isCharging: false, isACPower: true, at: now)
let batteryOnly = BatterySnapshot(level: 60, isCharging: false, isACPower: false, at: now)
check(DischargePolicy.gate(engine: engineUp, battery: ac, target: 40) == .ok, "gate ok")
check(DischargePolicy.gate(engine: engineDown, battery: ac, target: 40) == .engineNotRunning, "gate engine")
check(DischargePolicy.gate(engine: engineUnsupported, battery: ac, target: 40) == .unsupported, "gate unsupported")
check(DischargePolicy.gate(engine: engineUp, battery: batteryOnly, target: 40) == .notOnAC, "gate ac")
check(DischargePolicy.gate(engine: engineUp, battery: low, target: 40) == .atOrBelowTarget, "gate target")
check(DischargePolicy.shouldAutoStop(level: 40, target: 40), "auto stop at target")
check(DischargePolicy.shouldAutoStop(level: 39, target: 40), "auto stop below")
check(!DischargePolicy.shouldAutoStop(level: 41, target: 40), "no auto stop above")
check(
    DischargePolicy.outcomeWhenLoopNotDischarging(level: 65, target: 65) == .reachedTarget,
    "not discharging at target is reachedTarget"
)
check(
    DischargePolicy.outcomeWhenLoopNotDischarging(level: 64, target: 65) == .reachedTarget,
    "not discharging below target is reachedTarget"
)
check(
    DischargePolicy.outcomeWhenLoopNotDischarging(level: 80, target: 65) == .notStarted,
    "not discharging above target is notStarted"
)

// Caffeine
check(CaffeineCommand.arguments(mode: .idle, duration: .forever, guiPID: 99) == ["-i", "-w", "99"], "caf idle forever")
check(CaffeineCommand.arguments(mode: .idle, duration: .minutes(60), guiPID: 99) == ["-i", "-w", "99", "-t", "3600"], "caf idle 60")
check(CaffeineCommand.arguments(mode: .display, duration: .minutes(30), guiPID: 7) == ["-di", "-w", "7", "-t", "1800"], "caf display 30")
check(CaffeineMode.idle.label == "防挂断", "mode idle label")
check(CaffeineMode.display.label == "屏幕常亮", "mode display label")
check(CaffeineDuration.minutes(60).label == "1 小时", "duration label")

if failures > 0 {
    print("\(failures) failure(s)")
    exit(1)
}
print("OK")
