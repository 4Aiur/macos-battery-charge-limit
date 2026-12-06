// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import AppKit
import BatteryLimiterCore

/// Shows the menu-bar cat at several frame intervals so the animation can be
/// judged without a free menu-bar slot. Development tool; not part of the App.
///
/// Usage: swift run battery-limiter-preview
@MainActor
final class CatView: NSView {
    private let frames: [NSImage]
    private let standing = CatRenderer.standing()
    private var timer: Timer?
    private var frameIndex = 0
    private var lastTick = Date()
    private var accumulator: TimeInterval = 0

    var interval: TimeInterval = 0.105
    var animates = true

    init(style: CatRenderer.Style) {
        frames = CatRenderer.frames(style: style)
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 96, height: 116)
    }

    private func tinted(_ image: NSImage, color: NSColor) -> NSImage {
        let output = NSImage(size: image.size)
        output.lockFocus()
        color.set()
        NSRect(origin: .zero, size: image.size).fill()
        image.draw(in: NSRect(origin: .zero, size: image.size), from: .zero,
                   operation: .destinationIn, fraction: 1)
        output.unlockFocus()
        return output
    }

    func start() {
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        let now = Date()
        let elapsed = min(0.25, now.timeIntervalSince(lastTick))
        lastTick = now
        guard animates else { return }

        accumulator += elapsed
        let advanced = Int(accumulator / max(0.02, interval))
        if advanced > 0 {
            accumulator -= Double(advanced) * interval
            frameIndex = (frameIndex + min(advanced, 4)) % frames.count
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let image = animates ? frames[frameIndex] : standing
        let light = NSColor(white: 0.93, alpha: 1)
        let dark = NSColor(white: 0.12, alpha: 1)
        let icon = CatRenderer.size

        // Real menu-bar size on a light strip and a dark strip.
        let rowY = bounds.height - icon.height
        light.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: rowY, width: 46, height: icon.height), xRadius: 4, yRadius: 4).fill()
        image.draw(in: NSRect(x: 11, y: rowY, width: icon.width, height: icon.height), from: .zero,
                   operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)

        dark.setFill()
        NSBezierPath(roundedRect: NSRect(x: 50, y: rowY, width: 46, height: icon.height), xRadius: 4, yRadius: 4).fill()
        tinted(image, color: .white).draw(in: NSRect(x: 61, y: rowY, width: icon.width, height: icon.height), from: .zero,
                                          operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)

        // Enlarged 4x, to judge the drawing itself.
        let bigWidth = icon.width * 4
        let bigHeight = icon.height * 4
        light.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 96, height: 88), xRadius: 6, yRadius: 6).fill()
        image.draw(in: NSRect(x: (96 - bigWidth) / 2, y: (88 - bigHeight) / 2, width: bigWidth, height: bigHeight),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var views: [CatView] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 340),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Battery Limiter · 菜单栏猫预览"
        window.center()

        // Same numbers as CatAnimator: 0.105s idle → 0.05s at full load,
        // discharge capped at 0.05s but with the bounding pose.
        let specs: [(String, TimeInterval, Bool, CatRenderer.Style)] = [
            ("空闲 0.105s/帧", 0.105, true, .run),
            ("中载 0.078s/帧", 0.078, true, .run),
            ("满载 0.05s/帧", 0.05, true, .run),
            ("放电 0.089s/帧 · 跃起", 0.089, true, .bound),
            ("放电+满载 0.05s/帧", 0.05, true, .bound),
            ("不动（站姿）", 0.105, false, .run),
        ]

        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.alignment = .top
        stack.spacing = 16
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 18, bottom: 18, right: 18)

        for (label, interval, animates, style) in specs {
            let column = NSStackView()
            column.orientation = .vertical
            column.alignment = .centerX
            column.spacing = 8

            let view = CatView(style: style)
            view.interval = interval
            view.animates = animates
            view.translatesAutoresizingMaskIntoConstraints = false
            view.widthAnchor.constraint(equalToConstant: 96).isActive = true
            view.heightAnchor.constraint(equalToConstant: 116).isActive = true
            view.start()
            views.append(view)

            let caption = NSTextField(labelWithString: label)
            caption.font = NSFont.systemFont(ofSize: 11)
            caption.alignment = NSTextAlignment.center
            caption.maximumNumberOfLines = 2

            column.addArrangedSubview(view)
            column.addArrangedSubview(caption)
            stack.addArrangedSubview(column)
        }

        window.contentView = stack
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@MainActor
func runPreview() {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    app.run()
}

MainActor.assumeIsolated { runPreview() }
