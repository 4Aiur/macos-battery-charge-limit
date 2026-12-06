// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import AppKit
import SwiftUI
import BatteryLimiterCore

@main
struct BatteryLimiterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel.shared
    @StateObject private var cat = CatAnimator()

    init() {
        // Development helper: render the menu bar panel into a PNG and exit.
        // It renders its own window into a bitmap, so it needs no screen
        // recording permission.
        // Usage: BatteryLimiter --snapshot <path> [--language en|zh]
        if SnapshotRenderer.outputPath(arguments: CommandLine.arguments) != nil {
            SnapshotRenderer.run(model: AppModel.shared, arguments: CommandLine.arguments)
            exit(EXIT_SUCCESS)
        }
    }

    var body: some Scene {
        MenuBarExtra {
            PopoverView(model: model)
        } label: {
            Image(nsImage: cat.image)
                .accessibilityLabel("Battery Limiter, \(model.level)%")
                .help("Battery Limiter")
        }
        .menuBarExtraStyle(.window)
    }
}

/// Renders the panel offscreen for documentation images.
enum SnapshotRenderer {
    static func outputPath(arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: "--snapshot"),
              index + 1 < arguments.count
        else {
            return nil
        }
        return arguments[index + 1]
    }

    /// `--language en` / `--language zh` overrides the stored preference.
    @MainActor
    static func applyLanguageOverride(arguments: [String], model: AppModel) {
        guard let index = arguments.firstIndex(of: "--language"),
              index + 1 < arguments.count
        else {
            return
        }
        switch arguments[index + 1].lowercased() {
        case "en", "english": model.applyLanguageOverride(.english)
        case "zh", "zh-hans", "chinese": model.applyLanguageOverride(.simplifiedChinese)
        default: break
        }
    }

    @MainActor
    static func run(model: AppModel, arguments: [String]) {
        applyLanguageOverride(arguments: arguments, model: model)
        guard let path = outputPath(arguments: arguments) else { return }

        // Documentation images must look the same on every machine, so the
        // "the engine points at an old path" warning is left out: it depends on
        // where the app bundle happens to sit, not on what the app does.
        model.snapshotMode = true

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let hosting = NSHostingController(rootView: PopoverView(model: model))
        hosting.sizingOptions = [.preferredContentSize]

        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled]
        window.title = "Battery Limiter"
        window.setContentSize(NSSize(width: 360, height: 600))
        window.orderFront(nil)

        // Let SwiftUI lay the panel out before grabbing it.
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))

        guard let contentView = window.contentView else {
            fputs("snapshot failed: no content view\n", stderr)
            return
        }

        // The panel background is a translucent material that the WindowServer
        // composites, so it never appears in a bitmap. Fill it in first.
        let bounds = contentView.bounds
        guard let rep = contentView.bitmapImageRepForCachingDisplay(in: bounds) else {
            fputs("snapshot failed: no bitmap rep\n", stderr)
            return
        }
        if let context = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            context.cgContext.setFillColor(NSColor(calibratedWhite: 0.13, alpha: 1).cgColor)
            context.cgContext.fill(bounds)
            NSGraphicsContext.restoreGraphicsState()
        }
        contentView.cacheDisplay(in: bounds, to: rep)

        guard let png = rep.representation(using: .png, properties: [:]) else {
            fputs("snapshot failed: no png\n", stderr)
            return
        }
        try? png.write(to: URL(fileURLWithPath: path))
        print("\(path) \(rep.pixelsWide)x\(rep.pixelsHigh)")
    }
}
