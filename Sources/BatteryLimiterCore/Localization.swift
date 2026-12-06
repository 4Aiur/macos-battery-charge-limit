// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

/// The languages the app ships with.
public enum AppLanguage: String, CaseIterable, Sendable {
    /// Follow the system language.
    case system
    case english
    case simplifiedChinese

    /// The name shown in the picker, always in that language itself.
    public var displayName: String {
        switch self {
        case .system: return L10n.t("language.system")
        case .english: return "English"
        case .simplifiedChinese: return "简体中文"
        }
    }

    /// Resolves `system` against the user's preferred languages.
    public func resolved(preferredLanguages: [String] = Locale.preferredLanguages) -> AppLanguage {
        guard self == .system else { return self }
        for identifier in preferredLanguages {
            let lower = identifier.lowercased()
            if lower.hasPrefix("zh") {
                return .simplifiedChinese
            }
            if lower.hasPrefix("en") {
                return .english
            }
        }
        return .english
    }
}

/// Runtime localisation. The strings live in code rather than in `.lproj`
/// bundles on purpose: the app bundle is assembled by `scripts/build-app.sh`,
/// which does not copy SwiftPM resource bundles, and a code table makes the
/// in-app switch instant.
public enum L10n {
    private static let lock = NSLock()
    private static var language: AppLanguage = .system

    /// The language actually used for rendering.
    public static var current: AppLanguage {
        lock.lock()
        defer { lock.unlock() }
        return language.resolved()
    }

    public static func set(_ newLanguage: AppLanguage) {
        lock.lock()
        language = newLanguage
        lock.unlock()
    }

    public static func t(_ key: String) -> String {
        table[current]?[key] ?? table[.english]?[key] ?? key
    }

    public static func t(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: t(key), arguments: arguments)
    }

    private static let table: [AppLanguage: [String: String]] = [
        .english: Strings.english,
        .simplifiedChinese: Strings.simplifiedChinese,
    ]

    /// Every key must exist in every language; the self test checks this.
    public static var allKeys: Set<String> {
        Set(Strings.english.keys)
    }

    /// The translated string for a key in a specific language, for the self test.
    public static func string(_ key: String, in language: AppLanguage) -> String? {
        table[language]?[key]
    }

    /// Every key of a language, for the self test.
    public static func keys(in language: AppLanguage) -> Set<String> {
        Set(table[language]?.keys ?? [:].keys)
    }
}

enum Strings {
    static let english: [String: String] = [
        // Language
        "language.system": "System",
        "language.title": "Language",

        // Header
        "engine.title": "Engine",
        "engine.notFound": "bclm_loop not found",
        "engine.running": "running",
        "engine.loaded": "loaded, not running",
        "engine.stopped": "stopped",
        "engine.mode": "mode %d",
        "engine.mode.software": "software mode",
        "engine.mode.firmware": "firmware mode",
        "engine.launchDaemon": "LaunchDaemon",
        "engine.notLoaded": "not loaded",

        // Power / band
        "power.battery": "On battery",
        "power.charging": "Charging · plugged in",
        "power.plugged": "Plugged in",
        "power.capped": "At the %d%% limit · plugged in",
        "power.unknown": "Battery state unknown",

        "band.capped": "At the %d%% limit · charges again at %d%%",
        "band.holding": "Holding the limit · charges again at %d%%",
        "band.charging": "Below %d%% · charging",

        // Health
        "health.title": "Battery health",
        "health.percent": "Health %d%%",
        "health.capacity": "%d/%d mAh",
        "health.cycles": "%d cycles",
        "health.temperature": "%.1f°C",
        "health.help": "Health is full-charge capacity ÷ design capacity; cycles count full charges",

        // Power
        "power.watt.charging": "%.1fW into the battery",
        "power.watt.discharging": "%.1fW from the battery",
        "power.watt.system": "%.1fW system",
        "power.watt.wall": "%.1fW from the wall",
        "power.help": "Instantaneous voltage × current, plus adapter losses. Not the adapter's nameplate rating.",

        // Target
        "target.title": "Charge limit",
        "target.apply": "Apply (password)",
        "target.enable": "Enable engine (password)",
        "target.missingBinary": "Built-in bclm_loop is missing — rebuild the app.",

        // Stop charging before sleep
        "sleep.title": "No charge in sleep",
        "sleep.hint": "Closed lid can't overshoot.",
        "info.sleepChargeOn": "Charging will stop before the Mac sleeps.",
        "info.sleepChargeOff": "Charging before sleep is off.",
        "error.preferencesFailed": "Could not save the settings for the daemon.",

        // Discharge
        "discharge.title": "Quick discharge",
        "discharge.starting": "Sending the discharge command…",
        "discharge.confirmed": "Discharging, %d%% to go",
        "discharge.ineffective": "Discharge did not start",
        "discharge.stopping": "Stopping the discharge…",
        "discharge.reached": "Reached the %d%% target, discharge stopped",
        "discharge.help": "Speed follows the machine's load (roughly 10% an hour). Emergency recovery: sudo smc -k CH0J -w 00",
        "discharge.notNeeded": "The battery is already at or below the %d%% target — nothing to discharge",
        "discharge.autoStop": "Stops at %d%% · Emergency recovery: sudo smc -k CH0J -w 00",
        "discharge.needsAC": "Plug in the charger first.",
        "discharge.gate.engine": "Enable the engine first.",
        "discharge.gate.unsupported": "This bclm_loop build has no usable discharge interface.",
        "discharge.gate.target": "Already at the target.",
        "discharge.confirmTitle": "Confirm quick discharge?",
        "discharge.confirmBody": "The charger stays plugged in while the battery drains to %d%%. Do not close the lid and do not leave it unattended.",
        "discharge.confirm": "Start discharging",
        "discharge.cancel": "Cancel",

        // Keep awake
        "caffeine.title": "Keep awake",
        "caffeine.mode": "Mode",
        "caffeine.duration": "Duration",
        "caffeine.mode.idle": "Idle sleep",
        "caffeine.mode.display": "Display on",
        "caffeine.mode.system": "System sleep (AC only)",
        "caffeine.mode.all": "Prevent all",
        "caffeine.detail.idle": "Background jobs keep going; the lid still sleeps.",
        "caffeine.detail.display": "Screen stays on; the lid still sleeps.",
        "caffeine.detail.system": "Only while plugged in.",
        "caffeine.detail.all": "Screen, system and disk stay awake.",
        "caffeine.duration.forever": "Always",
        "caffeine.duration.minutes": "%d min",
        "caffeine.duration.hours1": "1 hour",
        "caffeine.duration.hours2": "2 hours",

        // Menu bar icon
        "icon.title": "Menu bar icon",
        "icon.mode.always": "Always",
        "icon.mode.discharging": "Only while discharging",
        "icon.mode.charging": "Only while charging",
        "icon.mode.never": "Never",
        "icon.hint.running": "The cat is running now: the animation costs power and speeds up the discharge.",
        "icon.hint.always": "“Always” costs power. Try “Only while discharging” or “Never”.",
        "icon.hint.discharging": "The cat only runs during a quick discharge — the battery is draining then anyway, and the animation speeds it up a bit.",
        "icon.hint.charging": "The cat only runs while charging; it stands still otherwise and barely uses any power.",
        "icon.hint.never": "A still cat lines up with the other menu bar icons and barely uses any power.",

        // Engine panel
        "engine.reinstall": "Reinstall",
        "engine.enable": "Enable",
        "engine.disable": "Stop",
        "engine.forceRemove": "Force remove",
        "engine.chooseBinary": "External…",
        "engine.restoreBuiltin": "Use built-in",
        "engine.oldPath": "The engine still points at an old path.",
        "engine.repair": "Fix",

        // Login item
        "login.title": "Launch at login",
        "login.hint": "Starts the menu bar app when you log in. The engine itself already starts at boot.",
        "login.stale": "The saved app path no longer exists — switch this off and on again to point it at the current app.",

        // Messages
        "info.targetApplied": "Limit set to %d%%",
        "info.engineDisabled": "Engine stopped, charging is unrestricted again.",
        "info.loginItemInstalled": "Launch at login is on.",
        "info.loginItemRemoved": "Launch at login is off.",
        "info.reachedTarget": "Reached the %d%% target, discharge stopped.",
        "error.userCancelled": "Cancelled, the limit was not changed.",
        "error.persistFailed": "Could not apply the limit.",
        "error.targetMismatch": "The command ran, but the plist still says %@.",
        "error.writeFailed": "Could not write the command file: %@",
        "error.notStarted": "bclm_loop did not start discharging: this Mac may not support quick discharge (no CH0J/CH0I), or it runs in firmware mode.",
        "error.unexpected": "Unexpected error: %@",
        "error.loginItemFailed": "Could not update the login item.",
        "warning.stale": "The last run did not exit cleanly. If the Mac is plugged in but not charging, press “Reinstall” or run sudo smc -k CH0J -w 00.",
        "notice.systemLimit": "macOS %@ ships its own charge limit (System Settings → Battery). Use that day to day; this tool is only needed for quick discharge.",

        // Footer
        "footer.quit": "Quit",
    ]

    static let simplifiedChinese: [String: String] = [
        // 语言
        "language.system": "跟随系统",
        "language.title": "语言",

        // 顶部
        "engine.title": "引擎",
        "engine.notFound": "未找到 bclm_loop",
        "engine.running": "运行中",
        "engine.loaded": "已加载，未运行",
        "engine.stopped": "已停用",
        "engine.mode": "模式 %d",
        "engine.mode.software": "软件模式",
        "engine.mode.firmware": "固件模式",
        "engine.launchDaemon": "LaunchDaemon",
        "engine.notLoaded": "未加载",

        // 供电 / 区间
        "power.battery": "电池供电",
        "power.charging": "充电中 · 已插电",
        "power.plugged": "已插电",
        "power.capped": "已达上限 %d%% · 已插电",
        "power.unknown": "电量未知",

        "band.capped": "已达上限 %d%% · 掉到 %d%% 或拔掉电源后恢复充电",
        "band.holding": "维持上限中 · 掉到 %d%% 才恢复充电",
        "band.charging": "低于 %d%%，充电中",

        // 电池健康
        "health.title": "电池健康",
        "health.percent": "健康 %d%%",
        "health.capacity": "%d/%d mAh",
        "health.cycles": "循环 %d 次",
        "health.temperature": "%.1f°C",
        "health.help": "健康度 = 当前满充容量 ÷ 出厂设计容量；循环次数为电池完整充放次数",

        // 功率
        "power.watt.charging": "充入电池 %.1fW",
        "power.watt.discharging": "电池输出 %.1fW",
        "power.watt.system": "系统 %.1fW",
        "power.watt.wall": "墙插 %.1fW",
        "power.help": "瞬时电压 × 电流，并计入适配器损耗；不是适配器铭牌上的额定值。",

        // 目标上限
        "target.title": "目标上限",
        "target.apply": "应用（需密码）",
        "target.enable": "启用引擎（需密码）",
        "target.missingBinary": "内置 bclm_loop 缺失，请重新构建 App。",

        // 睡前停止充电
        "sleep.title": "睡前停止充电",
        "sleep.hint": "合盖过夜也不会冲过上限。",
        "info.sleepChargeOn": "已开启：睡前会先停止充电。",
        "info.sleepChargeOff": "已关闭：睡前不再停止充电。",
        "error.preferencesFailed": "无法保存给守护进程的设置。",

        // 快速放电
        "discharge.title": "快速放电",
        "discharge.starting": "正在发送放电命令…",
        "discharge.confirmed": "放电中，还剩 %d%% 到目标",
        "discharge.ineffective": "放电没有开始",
        "discharge.stopping": "正在停止放电…",
        "discharge.reached": "已到达目标 %d%%，放电已自动停止",
        "discharge.help": "速度取决于机器负载（大约每小时 10%）。紧急恢复：sudo smc -k CH0J -w 00",
        "discharge.notNeeded": "当前电量已在目标 %d%% 以内，无需放电",
        "discharge.autoStop": "到 %d%% 自动停 · 紧急恢复 sudo smc -k CH0J -w 00",
        "discharge.needsAC": "需要先接上电源。",
        "discharge.gate.engine": "先启用引擎再放电。",
        "discharge.gate.unsupported": "当前 bclm_loop 没有可用的放电接口。",
        "discharge.gate.target": "电量已不高于目标，无需放电。",
        "discharge.confirmTitle": "确认快速放电？",
        "discharge.confirmBody": "电源保持插着，电池放到 %d%%。期间请勿合盖，也别无人值守。",
        "discharge.confirm": "开始放电",
        "discharge.cancel": "取消",

        // 阻止休眠
        "caffeine.title": "阻止休眠",
        "caffeine.mode": "模式",
        "caffeine.duration": "时长",
        "caffeine.mode.idle": "防闲置",
        "caffeine.mode.display": "屏幕常亮",
        "caffeine.mode.system": "防系统（仅电源）",
        "caffeine.mode.all": "全部阻止",
        "caffeine.detail.idle": "后台任务继续；合盖仍会睡。",
        "caffeine.detail.display": "屏幕常亮；合盖仍会睡。",
        "caffeine.detail.system": "仅插电时有效。",
        "caffeine.detail.all": "屏幕、系统、磁盘都不睡。",
        "caffeine.duration.forever": "一直",
        "caffeine.duration.minutes": "%d 分钟",
        "caffeine.duration.hours1": "1 小时",
        "caffeine.duration.hours2": "2 小时",

        // 菜单栏图标
        "icon.title": "菜单栏图标",
        "icon.mode.always": "一直动",
        "icon.mode.discharging": "仅放电时",
        "icon.mode.charging": "仅充电时",
        "icon.mode.never": "不动",
        "icon.hint.running": "小猫现在在动：动画很耗电，放电时会明显加快掉电速度。",
        "icon.hint.always": "「一直动」很耗电。不放电时建议改成「仅放电时」或「不动」。",
        "icon.hint.discharging": "只有快速放电时小猫才动——那时本来就在掉电，动画会再快一点。",
        "icon.hint.charging": "只有充电时小猫才动，其余时间静止，几乎不耗电。",
        "icon.hint.never": "静止时与其它菜单栏图标对齐，也几乎不耗电。",

        // 引擎
        "engine.reinstall": "重装",
        "engine.enable": "启用",
        "engine.disable": "停用",
        "engine.forceRemove": "强制移除",
        "engine.chooseBinary": "外部…",
        "engine.restoreBuiltin": "恢复内置",
        "engine.oldPath": "引擎仍指向旧路径。",
        "engine.repair": "修复",

        // 开机自启
        "login.title": "开机自启",
        "login.hint": "登录后自动打开菜单栏 App；引擎本身已经随系统启动。",
        "login.stale": "保存的 App 路径已失效，关掉再打开一次即可指向当前 App。",

        // 提示
        "info.targetApplied": "上限已设为 %d%%",
        "info.engineDisabled": "引擎已停用，恢复普通充电。",
        "info.loginItemInstalled": "已开启开机自启。",
        "info.loginItemRemoved": "已关闭开机自启。",
        "info.reachedTarget": "已到达目标 %d%%，放电已自动停止。",
        "error.userCancelled": "已取消，上限未变。",
        "error.persistFailed": "应用失败。",
        "error.targetMismatch": "命令已执行，但 plist 中的目标仍为 %@。",
        "error.writeFailed": "写入命令文件失败：%@",
        "error.notStarted": "bclm_loop 没有进入放电状态：这台机器可能不支持快速放电（缺少 CH0J/CH0I），或当前处于固件模式。",
        "error.unexpected": "出现意外错误：%@",
        "error.loginItemFailed": "无法更新开机自启项。",
        "warning.stale": "检测到上次未干净退出。若插电后不充电，点「重装」或执行 sudo smc -k CH0J -w 00。",
        "notice.systemLimit": "macOS %@ 已自带充电上限（系统设置 → 电池），日常限充建议直接用系统的；本工具只在需要快速放电时才有意义。",

        // 底部
        "footer.quit": "退出",
    ]
}
