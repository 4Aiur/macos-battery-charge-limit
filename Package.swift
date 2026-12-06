// swift-tools-version: 5.9
// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import PackageDescription

let package = Package(
    name: "BatteryLimiter",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "battery-limiter", targets: ["BatteryLimiter"]),
        .executable(name: "battery-limiter-core-selftest", targets: ["BatteryLimiterSelfTest"]),
        .executable(name: "battery-limiter-preview", targets: ["BatteryLimiterPreview"]),
        .executable(name: "battery-limiter-language-check", targets: ["BatteryLimiterLanguageCheck"]),
        .executable(name: "battery-limiter-icon", targets: ["BatteryLimiterIcon"]),
    ],
    targets: [
        .target(name: "BatteryLimiterCore"),
        .executableTarget(name: "BatteryLimiter", dependencies: ["BatteryLimiterCore"]),
        .executableTarget(name: "BatteryLimiterSelfTest", dependencies: ["BatteryLimiterCore"]),
        .executableTarget(name: "BatteryLimiterPreview", dependencies: ["BatteryLimiterCore"]),
        .executableTarget(name: "BatteryLimiterLanguageCheck", dependencies: ["BatteryLimiterCore"]),
        .executableTarget(name: "BatteryLimiterIcon", dependencies: ["BatteryLimiterCore"]),
    ]
)
