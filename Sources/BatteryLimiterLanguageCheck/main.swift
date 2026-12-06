// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import AppKit
import SwiftUI
import BatteryLimiterCore

/// Checks that a picker menu rebuilt after a language change shows the new
/// language. Development tool; not part of the app.
@MainActor
final class Checker: NSObject, NSApplicationDelegate {
    private var window: NSWindow!
    private var popUp: NSPopUpButton!
    private var button: NSButton!

    func applicationDidFinishLaunching(_ notification: Notification) {
        L10n.set(.simplifiedChinese)

        let hosting = NSHostingController(rootView: RootView())
        hosting.sizingOptions = [.preferredContentSize]
        window = NSWindow(contentViewController: hosting)
        window.setContentSize(NSSize(width: 360, height: 120))
        window.orderFront(nil)

        RunLoop.current.run(until: Date().addingTimeInterval(0.8))

        // Find the picker's backing pop-up button.
        popUp = findPopUp(in: window.contentView)
        guard let popUp else {
            print("FAIL: no pop-up button found")
            exit(1)
        }

        print("chinese menu: \(popUp.itemTitles)")

        // Switch language and rebuild the view.
        L10n.set(.english)
        if !CommandLine.arguments.contains("--no-rebuild") {
            hosting.rootView = RootView()
            hosting.view.needsLayout = true
            window.contentView?.needsLayout = true
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.8))

        if let rebuilt = findPopUp(in: window.contentView) {
            print("english menu: \(rebuilt.itemTitles)")
            let ok = rebuilt.itemTitles.allSatisfy { $0.contains("Prevent") || $0.contains("display") }
            print(ok ? "PASS: menu rebuilt in the new language" : "FAIL: menu still stale")
            exit(ok ? 0 : 1)
        }
        print("FAIL: no pop-up after rebuild")
        exit(1)
    }

    private func findPopUp(in view: NSView?) -> NSPopUpButton? {
        guard let view else { return nil }
        if let button = view as? NSPopUpButton { return button }
        for subview in view.subviews {
            if let found = findPopUp(in: subview) { return found }
        }
        return nil
    }
}

struct RootView: View {
    @State private var mode: CaffeineMode = .idle
    var body: some View {
        VStack {
            Picker("Mode", selection: $mode) {
                ForEach(CaffeineMode.allCases, id: \.self) { value in
                    Text(value.localizedLabel).tag(value)
                }
            }
            .pickerStyle(.menu)
            // The fix: a new identity makes SwiftUI build a fresh
            // NSPopUpButton, so its menu gets the current language.
            .id(L10n.current)
            .frame(width: 300)
        }
        .padding(20)
    }
}

@MainActor
func run() {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let checker = Checker()
    app.delegate = checker
    app.run()
}

MainActor.assumeIsolated { run() }
