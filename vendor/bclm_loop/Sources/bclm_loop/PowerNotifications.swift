// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import IOKit
import IOKit.pwr_mgt

/// Power domain message identifiers (see IOMessage.h).
private let kMessageSystemWillSleep: UInt32 = 0x280
private let kMessageSystemHasPoweredOn: UInt32 = 0x281
private let kMessageSystemWillPowerOn: UInt32 = 0x282

/// Watches macOS's sleep and wake announcements.
///
/// macOS tells applications shortly before a non-abortable sleep
/// (`kIOMessageSystemWillSleep`) and again after the machine has powered on
/// (`kIOMessageSystemHasPoweredOn`). That grace window is the only moment at
/// which a userspace tool can still change the charging behaviour: once the
/// machine sleeps, this process is suspended and cannot touch the SMC any more.
final class PowerNotifications {
    static let shared = PowerNotifications()

    /// Called shortly before the machine sleeps.
    var onWillSleep: (() -> Void)?
    /// Called after the machine wakes up.
    var onWake: (() -> Void)?

    private var portRef: IONotificationPortRef?
    private var notifier: io_object_t = 0
    private var kernelPort: io_connect_t = 0
    private var registered = false

    private init() {}

    /// Registers the callbacks. The notifications arrive on the run loop of the
    /// thread that registers them, so the caller has to keep its run loop
    /// running.
    func register() {
        guard !registered else { return }

        var port: IONotificationPortRef?
        var notifier: io_object_t = 0
        let context = Unmanaged.passUnretained(self).toOpaque()

        kernelPort = IORegisterForSystemPower(
            context,
            &port,
            { context, _, messageType, messageArgument in
                guard let context else { return }
                let watcher = Unmanaged<PowerNotifications>.fromOpaque(context).takeUnretainedValue()
                watcher.handle(messageType: messageType, messageArgument: messageArgument)
            },
            &notifier
        )

        guard kernelPort != 0, let port else {
            print("Could not register for sleep and wake notifications.")
            return
        }

        portRef = port
        self.notifier = notifier

        if let source = IONotificationPortGetRunLoopSource(port)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .defaultMode)
        }
        registered = true
        print("Registered for sleep and wake notifications.")
    }

    private func handle(messageType: UInt32, messageArgument: UnsafeMutableRawPointer?) {
        switch messageType {
        case kMessageSystemWillSleep:
            onWillSleep?()
            // The sleep notification has to be acknowledged, otherwise the
            // system waits 30 seconds before sleeping anyway.
            IOAllowPowerChange(kernelPort, Int(bitPattern: messageArgument ?? nil))
        case kMessageSystemHasPoweredOn:
            onWake?()
        case kMessageSystemWillPowerOn:
            break
        default:
            break
        }
    }

    deinit {
        if registered {
            IODeregisterForSystemPower(&notifier)
            if let portRef {
                IONotificationPortDestroy(portRef)
            }
            if kernelPort != 0 {
                IOServiceClose(kernelPort)
            }
        }
    }
}
