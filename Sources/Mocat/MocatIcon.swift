import AppKit
import CoreGraphics

@MainActor
enum MocatIcon {
    /// Mocat monochrome template menu bar icon (21×21pt).
    /// Always solid filled silhouette with knockout eyes & mouth:
    /// - Active proxy (System Proxy or TUN enabled while running): 100% opacity
    /// - Idle / Stopped: 45% opacity
    static func menuBarImage(
        isRunning: Bool,
        systemProxyEnabled: Bool,
        tunEnabled: Bool
    ) -> NSImage {
        let isProxying = isRunning && (systemProxyEnabled || tunEnabled)
        let size = NSSize(width: 21, height: 21)
        let image = NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }

            ctx.saveGState()
            let insetRect = rect.insetBy(dx: 0.5, dy: 0.5)
            let sx = insetRect.width / 48.0
            let sy = insetRect.height / 48.0
            ctx.translateBy(x: insetRect.minX, y: insetRect.maxY)
            ctx.scaleBy(x: sx, y: -sy)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)

            let cx: CGFloat = 26.4
            let baseY: CGFloat = 41.4
            let leftBaseX: CGFloat = 12.2
            let rightBaseX: CGFloat = 40.6

            // Solid body + pointed ears silhouette
            let body = CGMutablePath()
            body.move(to: CGPoint(x: leftBaseX, y: baseY - 1.2))
            body.addQuadCurve(to: CGPoint(x: rightBaseX, y: baseY - 1.2), control: CGPoint(x: cx, y: baseY + 1.6))
            body.addCurve(
                to: CGPoint(x: 36.2, y: 5.6),
                control1: CGPoint(x: 40.4, y: 27.2),
                control2: CGPoint(x: 39.0, y: 12.0)
            )
            body.addQuadCurve(to: CGPoint(x: 31.5, y: 11.8), control: CGPoint(x: 33.0, y: 7.8))
            body.addQuadCurve(to: CGPoint(x: 21.3, y: 11.8), control: CGPoint(x: cx, y: 11.0))
            body.addQuadCurve(to: CGPoint(x: 16.6, y: 5.6), control: CGPoint(x: 19.8, y: 7.8))
            body.addCurve(
                to: CGPoint(x: leftBaseX, y: baseY - 1.2),
                control1: CGPoint(x: 13.8, y: 12.0),
                control2: CGPoint(x: 12.4, y: 27.2)
            )
            body.closeSubpath()

            // Curled tail
            let tail = CGMutablePath()
            tail.move(to: CGPoint(x: leftBaseX + 0.4, y: baseY - 1.2))
            tail.addCurve(
                to: CGPoint(x: 6.0, y: 36.2),
                control1: CGPoint(x: 9.2, y: 40.3),
                control2: CGPoint(x: 6.8, y: 39.0)
            )
            tail.addCurve(
                to: CGPoint(x: 10.2, y: 29.2),
                control1: CGPoint(x: 4.8, y: 32.8),
                control2: CGPoint(x: 6.8, y: 29.4)
            )

            // Balanced oval eyes & "w" mouth
            let leftEye = CGRect(x: 18.2, y: 17.5, width: 4.2, height: 5.2)
            let rightEye = CGRect(x: 30.4, y: 17.5, width: 4.2, height: 5.2)

            let mouth = CGMutablePath()
            mouth.move(to: CGPoint(x: cx - 3.2, y: 25.6))
            mouth.addQuadCurve(to: CGPoint(x: cx, y: 24.9), control: CGPoint(x: cx - 1.6, y: 28.0))
            mouth.addQuadCurve(to: CGPoint(x: cx + 3.2, y: 25.6), control: CGPoint(x: cx + 1.6, y: 28.0))

            // Composite the whole silhouette at 100% inside the layer, then apply uniform alpha
            // so the body fill, outline stroke, and tail never double-blend at their seams.
            ctx.setAlpha(isProxying ? 1.0 : 0.45)
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            let solid = NSColor.labelColor.cgColor
            ctx.setFillColor(solid)
            ctx.setStrokeColor(solid)

            ctx.addPath(body)
            ctx.fillPath()
            ctx.setLineWidth(1.5 / sx)
            ctx.addPath(body)
            ctx.strokePath()
            ctx.setLineWidth(1.65 / sx)
            ctx.addPath(tail)
            ctx.strokePath()

            ctx.setBlendMode(.clear)
            ctx.fillEllipse(in: leftEye)
            ctx.fillEllipse(in: rightEye)
            ctx.setLineWidth(1.35 / sx)
            ctx.addPath(mouth)
            ctx.strokePath()
            ctx.endTransparencyLayer()

            ctx.restoreGState()
            return true
        }
        image.isTemplate = true
        return image
    }
}
