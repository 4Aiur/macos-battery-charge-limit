// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import AppKit
import Combine
import Foundation
import SwiftUI
import BatteryLimiterCore

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published private(set) var battery: BatterySnapshot?
    @Published private(set) var health: BatteryHealth?
    @Published private(set) var power: PowerTelemetry?
    @Published private(set) var status: LoopStatus?
    @Published private(set) var engine: EngineState = .empty
    @Published private(set) var pendingTarget: Int = 40
    @Published private(set) var dischargeIntent = false
    @Published private(set) var dischargeStatus: DischargeStatus = .off
    @Published private(set) var busy = false
    @Published private(set) var lastError: String?
    @Published private(set) var info: String?
    @Published private(set) var caffeineOn = false
    @Published private(set) var caffeineMode: CaffeineMode = .idle
    @Published private(set) var caffeineDuration: CaffeineDuration = .forever
    @Published private(set) var caffeineRemaining: TimeInterval?
    @Published private(set) var binaryPath: String?
    @Published private(set) var probeResult: Bool?
    @Published private(set) var loginItemEnabled = false
    @Published private(set) var loginItemStale = false
    /// Stop charging shortly before the Mac sleeps, so a closed lid cannot
    /// push the battery past the limit.
    @Published private(set) var stopChargingBeforeSleep = false
    /// The cat only runs while the battery is being discharged. A static icon
    /// lines up with the neighbouring menu bar icons and costs no CPU.
    @Published private(set) var catAnimationMode: CatAnimationMode = .discharging
    @Published private(set) var language: AppLanguage = .system

    /// Set while rendering documentation images so the panel does not show
    /// machine-specific diagnostics that depend on where the app bundle lives.
    var snapshotMode = false

    private var caffeineProcess: Process?
    private var caffeineStartedAt: Date?
    private var dischargeStartedAt: Date?
    private var timers: [Timer] = []
    private var userEditedTarget = false
    private var didProbeSupport = false
    private var cachedLaunchctl: (persistent: Bool, pid: Int?)?
    private var cachedLaunchctlAt = Date.distantPast
    private var healthReadAt = Date.distantPast
    private var repairingLoginItem = false

    private enum DefaultsKey {
        static let caffeineMode = "bclm.caffeineMode"
        static let caffeineMinutes = "bclm.caffeineMinutes"
        static let catAnimationMode = "bclm.catAnimationMode"
        static let language = "bclm.language"
    }

    private init() {
        let defaults = UserDefaults.standard
        binaryPath = EngineController.detectBinary()

        if let rawMode = defaults.string(forKey: DefaultsKey.caffeineMode),
           let mode = CaffeineMode(rawValue: rawMode) {
            caffeineMode = mode
        }
        if let minutes = defaults.object(forKey: DefaultsKey.caffeineMinutes) as? Int {
            caffeineDuration = minutes == 0 ? .forever : .minutes(minutes)
        }
        if let rawMode = defaults.string(forKey: DefaultsKey.catAnimationMode),
           let mode = CatAnimationMode(rawValue: rawMode) {
            catAnimationMode = mode
        }
        if let raw = defaults.string(forKey: DefaultsKey.language),
           let stored = AppLanguage(rawValue: raw) {
            language = stored
        }
        L10n.set(language)

        stopChargingBeforeSleep = DaemonPreferences.load().stopChargingBeforeSleep

        refresh()

        let refreshTimer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        RunLoop.main.add(refreshTimer, forMode: .common)

        // Power figures change every second; everything else is polled less
        // often to keep the app idle.
        let powerTimer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshPower() }
        }
        RunLoop.main.add(powerTimer, forMode: .common)

        let countdownTimer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tickCaffeine() }
        }
        RunLoop.main.add(countdownTimer, forMode: .common)

        timers = [refreshTimer, powerTimer, countdownTimer]
    }

    // MARK: - Derived state

    var level: Int {
        if let status, status.isFresh() {
            return status.batteryLevel
        }
        return battery?.level ?? 0
    }

    var target: Int {
        engine.target ?? pendingTarget
    }

    var lowerBound: Int {
        max(0, target - (engine.margin ?? 5))
    }

    var isDischarging: Bool {
        if dischargeStatus == .confirmed || dischargeStatus == .starting {
            return true
        }
        return status?.isFresh() == true && status?.isDischarging == true
    }

    var isCharging: Bool {
        if let status, status.isFresh() {
            return status.isCharging ?? false
        }
        return battery?.isCharging ?? false
    }

    var dischargeSupported: Bool {
        if let support = engine.supportsDischarge {
            return support
        }
        return probeResult ?? true
    }

    var engineSummary: String {
        guard binaryPath != nil else { return L10n.t("engine.notFound") }
        var text: String
        if engine.isRunning {
            text = L10n.t("engine.running")
        } else if engine.persistent {
            text = L10n.t("engine.loaded")
        } else {
            text = L10n.t("engine.stopped")
        }
        if let mode = engine.operateMode {
            // 0/1 write a software charge limit, 10/11 let the firmware do it.
            let isFirmware = mode == 10 || mode == 11
            text += " · " + L10n.t(isFirmware ? "engine.mode.firmware" : "engine.mode.software")
        }
        return text
    }

    /// Whether the Mac is charging, on battery or plugged in.
    var powerStateSummary: String {
        let ac: Bool
        let charging: Bool
        if let status, status.isFresh() {
            ac = status.isACPower ?? false
            charging = status.isCharging ?? false
        } else if let battery {
            ac = battery.isACPower
            charging = battery.isCharging
        } else {
            return L10n.t("power.unknown")
        }

        guard ac else { return L10n.t("power.battery") }
        if charging { return L10n.t("power.charging") }
        if let limit = engine.target, level >= limit {
            // The limit is engaged: macOS still shows the adapter as present,
            // so say plainly that charging is on hold.
            return L10n.t("power.capped", limit)
        }
        return L10n.t("power.plugged")
    }

    /// Live description of where the battery sits inside the charge band.
    var bandSummary: String {
        let margin = engine.margin ?? 5
        let lower = ChargeBand.lowerEdge(target: target, margin: margin)
        switch ChargeBand.phase(level: level, target: target, margin: margin) {
        case .capped:
            return L10n.t("band.capped", target, lower)
        case .holding:
            return L10n.t("band.holding", lower)
        case .charging:
            return L10n.t("band.charging", lower)
        }
    }

    var dischargeSummary: String {
        switch dischargeStatus {
        case .off: return ""
        case .starting: return L10n.t("discharge.starting")
        case .confirmed: return L10n.t("discharge.confirmed", max(0, level - target))
        case .ineffective: return L10n.t("discharge.ineffective")
        case .stopping: return L10n.t("discharge.stopping")
        case .reached: return L10n.t("discharge.reached", target)
        }
    }

    /// Orange for a real problem, green for "reached the target", grey otherwise.
    var dischargeSummaryColor: Color {
        switch dischargeStatus {
        case .ineffective: return .orange
        case .reached: return .green
        default: return .secondary
        }
    }

    /// One-line battery wear summary for the panel.
    var healthSummary: String? {
        guard let health else { return nil }
        var parts: [String] = []
        if let percent = health.healthPercent {
            parts.append(L10n.t("health.percent", percent))
            parts.append(L10n.t("health.capacity", health.maxCapacitymAh, health.designCapacitymAh))
        } else {
            parts.append(L10n.t("health.capacity", health.maxCapacitymAh, health.designCapacitymAh))
        }
        parts.append(L10n.t("health.cycles", health.cycleCount))
        if let temperature = health.temperatureCelsius {
            parts.append(L10n.t("health.temperature", temperature))
        }
        return parts.joined(separator: " · ")
    }

    /// Below 80% of design capacity is worth flagging.
    var healthNeedsAttention: Bool {
        guard let percent = health?.healthPercent else { return false }
        return percent < 80
    }

    /// macOS 26.4 and later ship Apple's own charge limit; the app says so
    /// instead of quietly duplicating it.
    var systemChargeLimitNotice: String? {
        guard SystemFeatures.systemChargeLimitAvailable else { return nil }
        return L10n.t("notice.systemLimit", SystemFeatures.systemVersionString)
    }

    /// The one-line status shown next to the title: the discharge progress
    /// while discharging, otherwise the reason the switch is blocked.
    var dischargeInlineStatus: String? {
        if !dischargeSummary.isEmpty { return dischargeSummary }
        return dischargeGateMessage
    }

    var dischargeInlineStatusColor: Color {
        dischargeSummary.isEmpty ? .secondary : dischargeSummaryColor
    }

    var canApply: Bool {
        guard binaryPath != nil, !busy else { return false }
        return pendingTarget != engine.target || !engine.persistent
    }

    /// Remaining keep-awake time, formatted for the panel.
    var caffeineRemainingText: String? {
        guard caffeineOn else { return nil }
        guard let remaining = caffeineRemaining else { return nil }
        let total = max(0, Int(remaining.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// True when the daemon still points at a binary other than this app's.
    var installedBinaryMismatch: Bool {
        EngineController.shouldWarnAboutBinaryMismatch(
            installed: engine.installedBinary,
            current: binaryPath,
            persistent: engine.persistent,
            snapshot: snapshotMode
        )
    }

    /// True while the cat is actually animating right now.
    var catAnimationRunning: Bool {
        catAnimationMode.shouldAnimate(isCharging: isCharging, isDischarging: isDischarging)
    }

    /// Explains the power cost of the animation, which matters most while the
    /// battery is being discharged.
    var catAnimationHint: String {
        if catAnimationRunning {
            return L10n.t("icon.hint.running")
        }
        switch catAnimationMode {
        case .always: return L10n.t("icon.hint.always")
        case .discharging: return L10n.t("icon.hint.discharging")
        case .charging: return L10n.t("icon.hint.charging")
        case .never: return L10n.t("icon.hint.never")
        }
    }

    /// Whether the charger is physically plugged in. The SMC `AC-W` key wins
    /// over the system state, which reports "on battery" while a forced
    /// discharge detaches the adapter.
    var adapterConnected: Bool {
        if let status, status.isFresh() {
            return status.isAdapterConnected(fallback: battery?.isACPower ?? false)
        }
        return battery?.isACPower ?? false
    }

    /// Power figures, formatted for the panel.
    var powerSummary: String? {
        guard let power else { return nil }
        var parts: [String] = []
        if let batteryWatts = power.batteryWatts {
            let magnitude = abs(batteryWatts)
            if batteryWatts >= 0 {
                parts.append(L10n.t("power.watt.charging", magnitude))
            } else {
                parts.append(L10n.t("power.watt.discharging", magnitude))
            }
        }
        if let systemWatts = power.systemWatts {
            parts.append(L10n.t("power.watt.system", systemWatts))
        }
        if let wallWatts = power.wallWatts, adapterConnected {
            parts.append(L10n.t("power.watt.wall", wallWatts))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var dischargeGate: DischargeGate {
        guard dischargeSupported else { return .unsupported }
        return DischargePolicy.gate(
            engine: engine,
            battery: battery,
            target: engine.target ?? pendingTarget,
            isAdapterConnected: adapterConnected
        )
    }

    var dischargeGateMessage: String? {
        guard !isDischarging else { return nil }
        switch dischargeGate {
        case .ok: return nil
        case .engineNotRunning: return L10n.t("discharge.gate.engine")
        case .unsupported: return L10n.t("discharge.gate.unsupported")
        case .notOnAC: return L10n.t("discharge.needsAC")
        case .atOrBelowTarget: return L10n.t("discharge.gate.target")
        }
    }

    var staleWarning: String? {
        guard let status, status.active, !status.isFresh() else { return nil }
        return L10n.t("warning.stale")
    }

    // MARK: - Refresh

    func refresh() {
        battery = BatteryReader.read()
        // Wear figures change slowly; reading them costs an IOKit property
        // dump, so they are refreshed far less often than the battery level.
        if health == nil || Date().timeIntervalSince(healthReadAt) >= 30 {
            health = BatteryHealthReader.read()
            healthReadAt = Date()
        }
        let rawStatus = StatusReader.read()
        let fresh = rawStatus?.isFresh() ?? false
        status = rawStatus

        // `launchctl print` is a subprocess; it only needs to run every few
        // seconds, so the result is cached in between.
        let now = Date()
        if cachedLaunchctl == nil || now.timeIntervalSince(cachedLaunchctlAt) >= 30 {
            cachedLaunchctl = EngineController.launchctlState()
            cachedLaunchctlAt = now
        }

        engine = EngineController.state(
            binaryPath: binaryPath,
            status: rawStatus,
            statusIsFresh: fresh,
            launchctl: cachedLaunchctl
        )

        loginItemEnabled = LoginItem.isInstalled
        loginItemStale = LoginItem.isStale

        // The app may have been moved since the login item was written. Point
        // the item at the current location instead of asking the user to toggle
        // it. The file lives in the user's own Library, so this needs no
        // password.
        if loginItemStale, !repairingLoginItem {
            repairLoginItem()
        }

        if !didProbeSupport, let binaryPath {
            didProbeSupport = true
            Task.detached(priority: .utility) { [weak self] in
                let supported = EngineController.probeDischargeSupport(binary: binaryPath)
                await MainActor.run { self?.probeResult = supported }
            }
        }

        if !userEditedTarget, let storedTarget = engine.target, pendingTarget != storedTarget {
            pendingTarget = storedTarget
        }

        updateDischargeState()
    }

    /// Samples the live power figures; called about once a second.
    private func refreshPower() {
        power = PowerTelemetryReader.read(adapterPresent: status?.adapterPresent)
    }

    private func updateDischargeState() {
        let freshStatus = status?.isFresh() == true ? status : nil

        guard engine.isRunning else {
            if dischargeIntent || dischargeStatus != .off {
                try? CommandFile.write(path: CommandFile.dischargeStopPath)
                dischargeIntent = false
                dischargeStatus = .off
                dischargeStartedAt = nil
            }
            return
        }

        guard let loopStatus = freshStatus else { return }

        let reachedTarget = DischargePolicy.shouldAutoStop(
            level: loopStatus.batteryLevel,
            target: loopStatus.targetBatteryLevel
        )

        if loopStatus.isDischarging {
            if dischargeStatus != .stopping {
                dischargeStatus = .confirmed
                dischargeIntent = true
            }
            if reachedTarget {
                try? CommandFile.write(path: CommandFile.dischargeStopPath)
                dischargeIntent = false
                dischargeStartedAt = nil
                dischargeStatus = .reached
                info = L10n.t("info.reachedTarget", loopStatus.targetBatteryLevel)
                lastError = nil
            }
            return
        }

        if dischargeStatus == .stopping {
            dischargeStatus = .off
            return
        }

        if dischargeIntent {
            // The loop may have started and stopped again within one poll
            // because the battery already sits at the target. That is a normal
            // outcome, not a failure.
            if DischargePolicy.outcomeWhenLoopNotDischarging(
                level: loopStatus.batteryLevel,
                target: loopStatus.targetBatteryLevel
            ) == .reachedTarget {
                dischargeIntent = false
                dischargeStartedAt = nil
                dischargeStatus = .reached
                info = L10n.t("info.reachedTarget", loopStatus.targetBatteryLevel)
                lastError = nil
                return
            }
            if let started = dischargeStartedAt, Date().timeIntervalSince(started) > 6 {
                // Never leave the switch armed if the loop did not accept it.
                try? CommandFile.write(path: CommandFile.dischargeStopPath)
                dischargeIntent = false
                dischargeStatus = .ineffective
                dischargeStartedAt = nil
                lastError = L10n.t("error.notStarted")
            }
            return
        }

        if dischargeStatus == .reached {
            // Keep the message until the battery moves away from the target.
            if !reachedTarget {
                dischargeStatus = .off
                info = nil
            }
            return
        }

        if dischargeStatus == .ineffective {
            // The message stays until the user tries again.
            return
        }

        if dischargeStatus != .ineffective {
            dischargeStatus = .off
        }
    }

    // MARK: - Target

    func setPendingTarget(_ value: Int) {
        let clamped = min(80, max(40, value))
        pendingTarget = clamped
        userEditedTarget = clamped != engine.target
        info = nil
    }

    func applyTarget() async {
        guard let binaryPath, !busy else { return }
        busy = true
        defer { busy = false }

        let requested = pendingTarget
        info = nil
        lastError = nil

        do {
            let result = try await runOffMain {
                try EngineController.persist(binary: binaryPath, target: requested, margin: 5)
            }
            if Shell.isUserCancelled(result) {
                lastError = L10n.t("error.userCancelled")
                return
            }
            if result.exitCode != 0 {
                lastError = result.combined.isEmpty ? L10n.t("error.persistFailed") : result.combined
                return
            }

            try? await Task.sleep(nanoseconds: 1_500_000_000)
            refresh()

            guard engine.target == requested else {
                lastError = L10n.t("error.targetMismatch", engine.target.map(String.init) ?? "?")
                return
            }

            // persist 的 unload 会触发 loop 的清理并停掉放电；状态归零，
            // 避免下一次轮询把它误判为「未生效」。
            if dischargeIntent || dischargeStatus != .off || status?.isDischarging == true {
                try? CommandFile.write(path: CommandFile.dischargeStopPath)
            }
            dischargeIntent = false
            dischargeStatus = .off
            dischargeStartedAt = nil

            userEditedTarget = false
            info = L10n.t("info.targetApplied", requested)
        } catch {
            lastError = L10n.t("error.unexpected", error.localizedDescription)
        }
    }

    func enableEngine() async {
        await applyTarget()
    }

    func disableEngine() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }

        info = nil
        lastError = nil

        do {
            let result: CommandResult
            if let binaryPath {
                result = try await runOffMain {
                    try EngineController.unpersist(binary: binaryPath)
                }
            } else {
                result = try await runOffMain {
                    try EngineController.forceRemove()
                }
            }

            if Shell.isUserCancelled(result) {
                lastError = L10n.t("error.userCancelled")
                return
            }
            if result.exitCode != 0 {
                lastError = result.combined.isEmpty ? L10n.t("error.persistFailed") : result.combined
                return
            }

            try? CommandFile.write(path: CommandFile.dischargeStopPath)
            dischargeIntent = false
            dischargeStatus = .off
            dischargeStartedAt = nil

            try? await Task.sleep(nanoseconds: 1_000_000_000)
            refresh()
            info = L10n.t("info.engineDisabled")
        } catch {
            lastError = L10n.t("error.unexpected", error.localizedDescription)
        }
    }

    // MARK: - Discharge

    func setDischarge(_ on: Bool) {
        guard !busy else { return }
        info = nil
        lastError = nil

        if on {
            let gate = dischargeSupported
                ? DischargePolicy.gate(engine: engine, battery: battery, target: engine.target ?? pendingTarget)
                : .unsupported
            guard gate == .ok else {
                lastError = dischargeGateMessage
                return
            }

            // Already at (or below) the target: nothing to discharge. Say so
            // plainly instead of failing later with "not started".
            let limit = engine.target ?? pendingTarget
            if let battery, DischargePolicy.shouldAutoStop(level: battery.level, target: limit) {
                dischargeStatus = .reached
                info = L10n.t("discharge.notNeeded", limit)
                return
            }

            do {
                try CommandFile.write(path: CommandFile.dischargePath)
                dischargeIntent = true
                dischargeStatus = .starting
                dischargeStartedAt = Date()
                probeResult = true
            } catch {
                lastError = L10n.t("error.writeFailed", error.localizedDescription)
            }
        } else {
            do {
                try CommandFile.write(path: CommandFile.dischargeStopPath)
                dischargeIntent = false
                dischargeStatus = .stopping
                dischargeStartedAt = nil
            } catch {
                lastError = L10n.t("error.writeFailed", error.localizedDescription)
            }
        }
    }

    // MARK: - Caffeine

    func setCaffeine(_ on: Bool) {
        if on {
            guard caffeineProcess == nil else { return }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
            process.arguments = CaffeineCommand.arguments(
                mode: caffeineMode,
                duration: caffeineDuration,
                guiPID: ProcessInfo.processInfo.processIdentifier
            )
            process.terminationHandler = { [weak self] finished in
                Task { @MainActor in
                    // Ignore a stale handler from a process we already replaced.
                    guard self?.caffeineProcess === finished else { return }
                    self?.caffeineProcess = nil
                    self?.caffeineOn = false
                    self?.caffeineStartedAt = nil
                    self?.caffeineRemaining = nil
                }
            }

            caffeineProcess = process
            do {
                try process.run()
                caffeineOn = true
                caffeineStartedAt = Date()
                tickCaffeine()
            } catch {
                caffeineProcess = nil
                lastError = L10n.t("error.unexpected", error.localizedDescription)
            }
        } else {
            caffeineProcess?.terminate()
            caffeineProcess = nil
            caffeineOn = false
            caffeineStartedAt = nil
            caffeineRemaining = nil
        }
    }

    func updateCaffeineSettings(mode: CaffeineMode? = nil, duration: CaffeineDuration? = nil) {
        let wasOn = caffeineOn
        if let mode { caffeineMode = mode }
        if let duration { caffeineDuration = duration }

        let defaults = UserDefaults.standard
        defaults.set(caffeineMode.rawValue, forKey: DefaultsKey.caffeineMode)
        defaults.set(caffeineDuration.seconds.map { $0 / 60 } ?? 0, forKey: DefaultsKey.caffeineMinutes)

        if wasOn {
            setCaffeine(false)
            setCaffeine(true)
        }
    }

    private func tickCaffeine() {
        guard caffeineOn, let started = caffeineStartedAt else { return }
        guard let seconds = caffeineDuration.seconds else {
            caffeineRemaining = nil
            return
        }
        let remaining = Double(seconds) - Date().timeIntervalSince(started)
        if remaining <= 0 {
            setCaffeine(false)
        } else {
            caffeineRemaining = remaining
        }
    }

    // MARK: - Settings

    func setCatAnimationMode(_ mode: CatAnimationMode) {
        catAnimationMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: DefaultsKey.catAnimationMode)
    }

    /// Used by the screenshot tool: switch language without touching the
    /// stored preference.
    func applyLanguageOverride(_ newLanguage: AppLanguage) {
        language = newLanguage
        L10n.set(newLanguage)
    }

    func setLanguage(_ newLanguage: AppLanguage) {
        language = newLanguage
        L10n.set(newLanguage)
        UserDefaults.standard.set(newLanguage.rawValue, forKey: DefaultsKey.language)
    }

    /// Tells the daemon to stop charging shortly before the Mac sleeps.
    func setStopChargingBeforeSleep(_ enabled: Bool) {
        stopChargingBeforeSleep = enabled
        var preferences = DaemonPreferences.load()
        preferences.stopChargingBeforeSleep = enabled
        do {
            try preferences.save()
            info = enabled
                ? L10n.t("info.sleepChargeOn")
                : L10n.t("info.sleepChargeOff")
        } catch {
            lastError = L10n.t("error.preferencesFailed")
        }
    }

    // MARK: - Login item

    /// Turns the "launch at login" item on or off.
    func setLoginItem(_ enabled: Bool) {
        lastError = nil
        if enabled {
            guard let bundlePath = Bundle.main.bundlePath as String? else {
                lastError = L10n.t("error.loginItemFailed")
                return
            }
            do {
                let loaded = try LoginItem.install(appPath: bundlePath)
                loginItemEnabled = LoginItem.isInstalled
                loginItemStale = LoginItem.isStale
                if !loaded {
                    info = L10n.t("info.loginItemInstalled")
                } else {
                    info = L10n.t("info.loginItemInstalled")
                }
            } catch {
                lastError = L10n.t("error.loginItemFailed")
            }
        } else {
            LoginItem.uninstall()
            loginItemEnabled = LoginItem.isInstalled
            loginItemStale = false
            info = L10n.t("info.loginItemRemoved")
        }
    }

    /// Points the login item at the current app location. Used when the app was
    /// moved after the item was written; needs no password because the file
    /// lives in the user's own Library.
    private func repairLoginItem() {
        repairingLoginItem = true
        defer { repairingLoginItem = false }

        guard let bundlePath = Bundle.main.bundlePath as String? else { return }
        _ = try? LoginItem.install(appPath: bundlePath)
        loginItemEnabled = LoginItem.isInstalled
        loginItemStale = LoginItem.isStale
    }

    // MARK: - Lifecycle

    func prepareForQuit() {
        shutdownSync()
        NSApplication.shared.terminate(nil)
    }

    func shutdownSync() {
        let activeStatus = status?.isFresh() == true && status?.isDischarging == true
        if dischargeIntent || dischargeStatus != .off || activeStatus {
            try? CommandFile.write(path: CommandFile.dischargeStopPath)
        }
        caffeineProcess?.terminate()
        caffeineProcess = nil
    }

    func clearMessages() {
        lastError = nil
        info = nil
    }

    private func runOffMain(_ work: @escaping () throws -> CommandResult) async throws -> CommandResult {
        try await Task.detached(priority: .userInitiated) {
            try work()
        }.value
    }
}
