// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import AppKit
import CoreGraphics

/// Draws the menu-bar cat frames. Original artwork, no third-party assets.
///
/// One bound is a ballistic arc: the cat pushes off low on the left, rises
/// while slowing down, peaks stretched out on the upper right, then falls with
/// gravity onto its front paws and gathers on the ground while sliding back to
/// the launch point. The spine arches when gathered and flattens in the air.
/// Legs are short and thick with paws, and the head is oversized, so it stays
/// readable (and cute) at menu-bar size.
public enum CatRenderer {
    /// Canvas size in points. The drawn cat is scaled and centred inside it
    /// (see `targetInkHeight`), so the extra room only exists to leave space
    /// for the animated frames' travel.
    public static let size = NSSize(width: 24, height: 21)

    /// Height of the drawn cat in points. Menu bar SF Symbols (lock, hexagon,
    /// display, …) are 16pt tall, so matching that keeps the icon aligned with
    /// its neighbours.
    public static let targetInkHeight: CGFloat = 16

    /// `bound` is used while forced discharging: a longer leap and a deeper
    /// arch, so the cat visibly bounds instead of merely running faster.
    public enum Style: Sendable {
        case run
        case bound
    }

    public static var frameCount: Int { keyframes.count }

    public static func frames(style: Style = .run) -> [NSImage] {
        let layout = layout(for: style)
        return keyframes.map { keyframe in
            image(keyframe: keyframe, layout: layout)
        }
    }

    /// Neutral pose used when animation is switched off.
    public static func standing() -> NSImage {
        image(keyframe: Keyframe(dx: 0, dy: 0, stretch: 0), layout: layout(for: .run))
    }

    /// Draws the standing cat centered in `rect`, scaled to fit. Used by the app icon.
    public static func drawStanding(in context: CGContext, in rect: CGRect, color: CGColor = CGColor(gray: 0.05, alpha: 1), eyeColor: CGColor? = nil) {
        let kf = Keyframe(dx: 0, dy: 0, stretch: 0)
        let layout = layout(for: .run)
        let reference = unalignedImage(keyframe: kf, layout: layout)
        guard let ink = inkBounds(of: reference), ink.width > 0, ink.height > 0 else { return }
        let scale = min(rect.width / (ink.width * 1.35), rect.height / (ink.height * 1.25))
        let tx = rect.midX - ink.midX * scale
        let ty = rect.midY - ink.midY * scale
        context.saveGState()
        context.translateBy(x: tx, y: ty)
        context.scaleBy(x: scale, y: scale)
        drawCat(in: context, keyframe: kf, layout: layout, color: color, eyeColor: eyeColor)
        context.restoreGState()
    }

    /// One bound, in travel offsets (points) and pose.
    ///
    /// The rise decelerates (0.0 → 0.9 → 1.4 → 1.6) and the fall accelerates
    /// (1.6 → 1.4 → 0.9 → 0.2 → -0.3), which is what reads as gravity; the
    /// last frames slide back along the ground while the legs gather.
    private struct Keyframe {
        var dx: CGFloat
        var dy: CGFloat
        /// +1 = stretched out in the air, -1 = gathered under the belly.
        var stretch: Double
    }

    private static let keyframes: [Keyframe] = [
        Keyframe(dx: -1.6, dy: 0.0, stretch: 0.6),   // push-off
        Keyframe(dx: -0.9, dy: 0.9, stretch: 1.0),
        Keyframe(dx: -0.2, dy: 1.4, stretch: 1.0),
        Keyframe(dx: 0.5, dy: 1.6, stretch: 0.9),    // apex
        Keyframe(dx: 1.0, dy: 1.4, stretch: 0.6),
        Keyframe(dx: 1.4, dy: 0.9, stretch: 0.2),
        Keyframe(dx: 1.6, dy: 0.2, stretch: -0.2),   // falling fast
        Keyframe(dx: 1.5, dy: -0.3, stretch: -0.6),  // landing
        Keyframe(dx: 0.8, dy: -0.6, stretch: -1.0),
        Keyframe(dx: -0.2, dy: -0.7, stretch: -1.0),
        Keyframe(dx: -1.1, dy: -0.5, stretch: -0.5),
        Keyframe(dx: -1.6, dy: -0.1, stretch: 0.2),  // gathering to push again
    ]

    private struct Layout {
        var baseX: CGFloat = 2.6
        var bodyY: CGFloat = 6.6
        var bodyThickness: CGFloat = 5.0
        var hipX: CGFloat = 4.6
        var shoulderX: CGFloat = 9.6
        var headOffset = CGPoint(x: 3.4, y: 3.2)
        var headWidth: CGFloat = 7.4
        var headHeight: CGFloat = 7.0
        var legWidth: CGFloat = 2.5
        var pawSize: CGFloat = 2.7
        var groundY: CGFloat = 2.5
        var frontReach: CGFloat = 2.8
        var backReach: CGFloat = 2.2
        var gatherFront: CGFloat = -1.4
        var gatherBack: CGFloat = 1.6
        /// Scales the keyframe travel: how far right and how far up at the apex.
        var travelX: CGFloat = 1.0
        var travelY: CGFloat = 1.0
        /// Spine flex: arched when gathered, sagging when stretched.
        var arch: CGFloat = 1.8
        var bend: CGFloat = 0.4
    }

    private static func layout(for style: Style) -> Layout {
        switch style {
        case .run:
            return Layout()
        case .bound:
            var layout = Layout()
            layout.frontReach = 3.2
            layout.backReach = 3.0
            layout.gatherFront = -1.8
            layout.gatherBack = 2.0
            layout.travelX = 1.25
            layout.travelY = 1.25
            layout.arch = 2.4
            layout.bend = 0.5
            return layout
        }
    }

    private static func image(keyframe: Keyframe, layout: Layout) -> NSImage {
        // Render once into a bitmap. A drawing-handler image would re-run the
        // whole vector drawing every time AppKit repaints the status item,
        // which showed up as ~15% CPU.
        let scale: CGFloat = 3
        let pixelsWide = Int((size.width * scale).rounded())
        let pixelsHigh = Int((size.height * scale).rounded())

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelsWide,
            pixelsHigh: pixelsHigh,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let graphics = NSGraphicsContext(bitmapImageRep: rep) else {
            return NSImage(size: size)
        }
        rep.size = size

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        let context = graphics.cgContext
        context.setShouldAntialias(true)
        context.scaleBy(x: scale, y: scale)
        // Scale and centre the artwork so its ink matches the other menu bar
        // icons instead of floating around inside the frame.
        context.translateBy(x: alignment.translateX, y: alignment.translateY)
        context.scaleBy(x: alignment.scale, y: alignment.scale)
        drawCat(in: context, keyframe: keyframe, layout: layout)
        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: size)
        image.addRepresentation(rep)
        image.isTemplate = true
        return image
    }

    // MARK: - Alignment

    private struct Alignment {
        var scale: CGFloat
        var translateX: CGFloat
        var translateY: CGFloat
    }

    /// Derived once from the neutral pose: the cat is scaled so its ink is
    /// `targetInkHeight` tall and translated so that ink sits in the middle of
    /// the canvas. Every frame uses the same transform, so the animation keeps
    /// its travel while the resting pose lines up with the other icons.
    private static let alignment: Alignment = {
        let reference = unalignedImage(keyframe: Keyframe(dx: 0, dy: 0, stretch: 0), layout: layout(for: .run))
        guard let bounds = inkBounds(of: reference), bounds.height > 0 else {
            return Alignment(scale: 1, translateX: 0, translateY: 0)
        }
        let scale = targetInkHeight / bounds.height
        let translateX = (size.width - bounds.width * scale) / 2 - bounds.minX * scale
        let translateY = (size.height - bounds.height * scale) / 2 - bounds.minY * scale
        return Alignment(scale: scale, translateX: translateX, translateY: translateY)
    }()

    private static func unalignedImage(keyframe: Keyframe, layout: Layout) -> NSImage {
        let scale: CGFloat = 3
        let pixelsWide = Int((size.width * scale).rounded())
        let pixelsHigh = Int((size.height * scale).rounded())

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelsWide,
            pixelsHigh: pixelsHigh,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let graphics = NSGraphicsContext(bitmapImageRep: rep) else {
            return NSImage(size: size)
        }
        rep.size = size

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        let context = graphics.cgContext
        context.setShouldAntialias(true)
        context.scaleBy(x: scale, y: scale)
        drawCat(in: context, keyframe: keyframe, layout: layout)
        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: size)
        image.addRepresentation(rep)
        image.isTemplate = true
        return image
    }

    /// Tight bounding box of everything drawn, in points with y pointing up.
    public static func inkBounds(of image: NSImage) -> CGRect? {
        let scale: CGFloat = 8
        let width = Int((image.size.width * scale).rounded())
        let height = Int((image.size.height * scale).rounded())
        guard width > 0, height > 0,
              let rep = NSBitmapImageRep(
                  bitmapDataPlanes: nil,
                  pixelsWide: width,
                  pixelsHigh: height,
                  bitsPerSample: 8,
                  samplesPerPixel: 4,
                  hasAlpha: true,
                  isPlanar: false,
                  colorSpaceName: .deviceRGB,
                  bytesPerRow: 0,
                  bitsPerPixel: 0
              ),
              let graphics = NSGraphicsContext(bitmapImageRep: rep)
        else {
            return nil
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        graphics.cgContext.clear(CGRect(x: 0, y: 0, width: width, height: height))
        image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()

        var minX = width, maxX = -1, minY = height, maxY = -1
        for y in 0..<height {
            for x in 0..<width {
                guard let pixel = rep.colorAt(x: x, y: y), pixel.alphaComponent > 0.05 else { continue }
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= 0 else { return nil }

        // colorAt uses a top-down y; convert back to points with y up.
        return CGRect(
            x: CGFloat(minX) / scale,
            y: CGFloat(height - 1 - maxY) / scale,
            width: CGFloat(maxX - minX + 1) / scale,
            height: CGFloat(maxY - minY + 1) / scale
        )
    }

    private static func drawCat(in context: CGContext, keyframe: Keyframe, layout: Layout, color: CGColor = CGColor(gray: 0.05, alpha: 1), eyeColor: CGColor? = nil) {
        let stretch = keyframe.stretch

        // Ballistic travel: the whole cat follows the arc.
        let offsetX = layout.baseX + layout.travelX * keyframe.dx
        let offsetY = layout.travelY * keyframe.dy

        context.saveGState()
        context.translateBy(x: offsetX, y: offsetY)

        let ink = color
        context.setFillColor(ink)
        context.setStrokeColor(ink)

        func leg(from hip: CGPoint, to foot: CGPoint, bend: CGFloat) {
            let mid = CGPoint(x: (hip.x + foot.x) / 2, y: (hip.y + foot.y) / 2)
            let dx = foot.x - hip.x
            let dy = foot.y - hip.y
            let length = max(0.001, sqrt(dx * dx + dy * dy))
            // Perpendicular pointing backward (toward -x) for a natural bend.
            var nx = -dy / length
            var ny = dx / length
            if nx > 0 { nx = -nx; ny = -ny }
            let knee = CGPoint(x: mid.x + nx * bend, y: mid.y + ny * bend)

            context.setLineWidth(layout.legWidth)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.beginPath()
            context.move(to: hip)
            context.addLine(to: knee)
            context.addLine(to: foot)
            context.strokePath()

            let paw = layout.pawSize
            context.fillEllipse(in: CGRect(
                x: foot.x - paw / 2,
                y: foot.y - paw / 2 + 0.1,
                width: paw,
                height: paw * 0.9
            ))
        }

        let hipPoint = CGPoint(x: layout.hipX, y: layout.bodyY + 0.2)
        let shoulder = CGPoint(x: layout.shoulderX, y: layout.bodyY + 0.7)

        // Tail
        let tailTip = CGPoint(
            x: 1.1 + 0.5 * CGFloat(stretch),
            y: 12.4 + 0.9 * CGFloat(stretch)
        )
        context.setLineWidth(1.5)
        context.setLineCap(.round)
        context.beginPath()
        context.move(to: CGPoint(x: hipPoint.x - 0.4, y: hipPoint.y + 1.0))
        context.addCurve(
            to: tailTip,
            control1: CGPoint(x: 1.5, y: 7.4),
            control2: CGPoint(x: 0.4, y: 10.0)
        )
        context.strokePath()

        // Spine: a thick curve that arches when gathered and sags when airborne.
        let arch = layout.arch * CGFloat(-stretch)
        let spineControl = CGPoint(
            x: (hipPoint.x + shoulder.x) / 2,
            y: max(hipPoint.y, shoulder.y) + 0.4 + arch
        )
        context.setLineWidth(layout.bodyThickness)
        context.setLineCap(.round)
        context.beginPath()
        context.move(to: hipPoint)
        context.addQuadCurve(to: shoulder, control: spineControl)
        context.strokePath()

        // Legs
        let frontHip = CGPoint(x: shoulder.x - 0.4, y: shoulder.y - 1.1)
        let backHip = CGPoint(x: hipPoint.x + 0.2, y: hipPoint.y - 1.1)
        if stretch >= 0 {
            let footY = layout.groundY + 0.3 + 0.9 * CGFloat(stretch)
            leg(from: frontHip, to: CGPoint(x: frontHip.x + layout.frontReach * CGFloat(stretch), y: footY), bend: 0)
            leg(from: backHip, to: CGPoint(x: backHip.x - layout.backReach * CGFloat(stretch), y: footY), bend: 0)
        } else {
            let gather = CGFloat(-stretch)
            let bend = layout.bend * gather
            let footY = layout.groundY + 0.3 - 0.3 * gather
            leg(from: frontHip, to: CGPoint(x: frontHip.x + layout.gatherFront * gather, y: footY), bend: bend)
            leg(from: backHip, to: CGPoint(x: backHip.x + layout.gatherBack * gather, y: footY), bend: bend)
        }

        // Head, tucked slightly when gathered.
        let headX = shoulder.x + layout.headOffset.x
        let headY = shoulder.y + layout.headOffset.y - 0.5 * CGFloat(max(0, -stretch))
        context.fillEllipse(in: CGRect(
            x: headX - layout.headWidth / 2,
            y: headY - layout.headHeight / 2,
            width: layout.headWidth,
            height: layout.headHeight
        ))

        // Ears
        context.beginPath()
        context.move(to: CGPoint(x: headX - 3.4, y: headY + 1.8))
        context.addLine(to: CGPoint(x: headX - 2.8, y: headY + 5.2))
        context.addLine(to: CGPoint(x: headX - 0.6, y: headY + 3.0))
        context.closePath()
        context.fillPath()

        context.beginPath()
        context.move(to: CGPoint(x: headX + 0.6, y: headY + 3.0))
        context.addLine(to: CGPoint(x: headX + 2.8, y: headY + 5.2))
        context.addLine(to: CGPoint(x: headX + 3.4, y: headY + 1.8))
        context.closePath()
        context.fillPath()

        // Eyes: transparent holes for template menu-bar icons; solid color for app icon.
        let leftEye = CGRect(x: headX - 2.1, y: headY - 0.2, width: 1.2, height: 1.45)
        let rightEye = CGRect(x: headX + 0.9, y: headY - 0.2, width: 1.2, height: 1.45)
        if let eyeColor {
            context.setFillColor(eyeColor)
            context.fillEllipse(in: leftEye)
            context.fillEllipse(in: rightEye)
            context.setFillColor(ink)
        } else {
            context.setBlendMode(.clear)
            context.fillEllipse(in: leftEye)
            context.fillEllipse(in: rightEye)
            context.setBlendMode(.normal)
        }

        context.restoreGState()
    }
}
