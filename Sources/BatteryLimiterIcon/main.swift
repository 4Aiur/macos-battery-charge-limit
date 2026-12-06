// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import AppKit
import BatteryLimiterCore
import Foundation

enum IconGenerator {
    static let size: CGFloat = 1024

    static func render() -> NSImage {
        let pixels = Int(size)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixels,
            pixelsHigh: pixels,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let graphics = NSGraphicsContext(bitmapImageRep: rep) else {
            fatalError("failed to create bitmap context")
        }
        rep.size = NSSize(width: size, height: size)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        let ctx = graphics.cgContext
        ctx.setShouldAntialias(true)

        // macOS app icon shape: 824x824 rounded rect centered in 1024x1024.
        let inset: CGFloat = 100
        let iconRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
        let radius: CGFloat = 185
        let path = CGPath(roundedRect: iconRect, cornerWidth: radius, cornerHeight: radius, transform: nil)

        // White background.
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0))
        ctx.fill(iconRect)
        ctx.restoreGState()

        // Black cat, enlarged and centered, with white eyes.
        let catRect = iconRect.insetBy(dx: 0, dy: 10).offsetBy(dx: 0, dy: -10)
        let catColor = CGColor(gray: 0.05, alpha: 1.0)
        let eyeColor = CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
        CatRenderer.drawStanding(in: ctx, in: catRect, color: catColor, eyeColor: eyeColor)

        // Subtle shadow under cat area (soft ellipse) for depth.
        // (kept minimal; the white cat already reads clearly)

        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: NSSize(width: size, height: size))
        image.addRepresentation(rep)
        return image
    }

    static func writePNG(_ image: NSImage, to url: URL) throws {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "IconGenerator", code: 1, userInfo: [NSLocalizedDescriptionKey: "failed to encode PNG"])
        }
        try png.write(to: url, options: .atomic)
    }
}

let args = CommandLine.arguments
guard args.count > 1 else {
    fputs("usage: battery-limiter-icon <output-1024.png>\n", stderr)
    exit(2)
}
let output = URL(fileURLWithPath: args[1])
try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
let image = IconGenerator.render()
try IconGenerator.writePNG(image, to: output)
print("wrote \(output.path)")
