// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import AppKit
import BatteryLimiterCore
import Darwin

/// Drives the menu-bar cat. Speed follows CPU load (like RunCat); forced
/// discharging swaps in the bounding pose but never runs faster than full load.
///
/// Frame pacing is computed from elapsed time instead of counting timer ticks,
/// so the cycle stays even even though the timer runs slower than the frame
/// rate.
///
/// The timer runs at 1 Hz while the icon is static and at 30 Hz while it
/// animates: waking the main thread makes AppKit rebuild the status item, and
/// a 30 Hz timer costs ~5% CPU even when it does nothing.
@MainActor
final class CatAnimator: ObservableObject {
    /// Fastest frame interval, shared by full CPU load and forced discharge.
    static let fastestInterval: TimeInterval = 0.05
    static let idleInterval: TimeInterval = 0.105
    private static let slowCadence: TimeInterval = 1.0
    private static let fastCadence: TimeInterval = 1.0 / 30.0

    @Published private(set) var image: NSImage

    private let runFrames: [NSImage]
    private let boundFrames: [NSImage]
    private let standing: NSImage
    private var timer: Timer?
    private var lastTick = Date()
    private var accumulator: TimeInterval = 0
    private var frameIndex = 0
    private var smoothedLoad = 0.0
    private var animating = false

    init() {
        runFrames = CatRenderer.frames(style: .run)
        boundFrames = CatRenderer.frames(style: .bound)
        standing = CatRenderer.standing()
        image = standing
        scheduleTimer(cadence: Self.slowCadence)
    }

    deinit {
        timer?.invalidate()
    }

    private func scheduleTimer(cadence: TimeInterval) {
        timer?.invalidate()
        let timer = Timer(timeInterval: cadence, repeats: true) { [weak self] _ in
            // Timer callbacks already run on the main thread, so no hop needed.
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        let now = Date()
        let elapsed = min(0.25, now.timeIntervalSince(lastTick))
        lastTick = now

        let model = AppModel.shared
        let animate = model.catAnimationMode.shouldAnimate(
            isCharging: model.isCharging,
            isDischarging: model.isDischarging
        )

        if animate != animating {
            animating = animate
            scheduleTimer(cadence: animate ? Self.fastCadence : Self.slowCadence)
            accumulator = 0
            lastTick = now
        }

        guard animating else {
            if image !== standing {
                image = standing
            }
            frameIndex = 0
            accumulator = 0
            return
        }

        let load = Self.cpuLoad()
        smoothedLoad = smoothedLoad * 0.85 + load * 0.15

        var interval = Self.idleInterval - (Self.idleInterval - Self.fastestInterval) * smoothedLoad
        if model.isDischarging {
            // A little quicker than idle, but never past the full-load cap.
            interval = max(Self.fastestInterval, interval * 0.85)
        }
        interval = max(Self.fastestInterval, interval)

        let frames = model.isDischarging ? boundFrames : runFrames
        accumulator += elapsed
        let advanced = Int(accumulator / interval)
        if advanced > 0 {
            accumulator -= Double(advanced) * interval
            frameIndex = (frameIndex + min(advanced, 4)) % frames.count
            image = frames[frameIndex]
        }
    }

    private static func cpuLoad() -> Double {
        var load = [Double](repeating: 0, count: 3)
        guard getloadavg(&load, 3) > 0 else { return 0 }
        let cores = Double(ProcessInfo.processInfo.activeProcessorCount)
        return min(1, max(0, load[0] / max(1, cores)))
    }
}
