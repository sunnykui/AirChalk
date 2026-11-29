import AppKit
import CoreGraphics
import QuartzCore

public enum ChalkTool: String, CaseIterable, Codable, Sendable {
    case freehand
    case arrow
    case rectangle
    case circle
    case stamp
    case note

    public var label: String {
        L10n.text("tool.\(rawValue)")
    }

    public var boardAction: BoardAction {
        switch self {
        case .freehand: return .toolFreehand
        case .arrow: return .toolArrow
        case .rectangle: return .toolRectangle
        case .circle: return .toolCircle
        case .stamp: return .toolStamp
        case .note: return .toolNote
        }
    }

    public var shortcutHint: String {
        switch self {
        case .freehand: return "F"
        case .arrow: return "A"
        case .rectangle: return "R"
        case .circle: return "C"
        case .stamp: return "N"
        case .note: return "T"
        }
    }

    @MainActor
    public func dynamicTooltip(using registry: HotkeyRegistry? = nil) -> String {
        let resolvedRegistry = registry ?? .shared
        if let combo = resolvedRegistry.binding(for: boardAction) {
            return "\(label) (\(combo.displayString))"
        }
        return label
    }

    public var tooltipWithShortcut: String {
        "\(label) (\(shortcutHint))"
    }

    public var symbolName: String {
        switch self {
        case .freehand: return "scribble.variable"
        case .arrow: return "arrow.up.right"
        case .rectangle: return "rectangle"
        case .circle: return "circle"
        case .stamp: return "1.circle.fill"
        case .note: return "textformat"
        }
    }
}

public final class StrokeSmoother {
    private let committedPath: CGMutablePath
    private var windowPoints: [CGPoint]
    private var previousInput: CGPoint?
    private var latestInput: CGPoint

    private let minSegmentLength: CGFloat
    private let collinearCosineThreshold: CGFloat

    public init(origin: CGPoint, minSegmentLength: CGFloat = 2.5, collinearCosineThreshold: CGFloat = 0.996) {
        self.committedPath = CGMutablePath()
        self.committedPath.move(to: origin)
        self.windowPoints = [origin, origin]
        self.previousInput = nil
        self.latestInput = origin
        self.minSegmentLength = minSegmentLength
        self.collinearCosineThreshold = collinearCosineThreshold
    }

    public var sampleCount: Int { windowPoints.count }

    public func append(_ point: CGPoint) {
        let dx = point.x - latestInput.x
        let dy = point.y - latestInput.y
        let dist = hypot(dx, dy)
        guard dist >= minSegmentLength else { return }

        if let prev = previousInput {
            let pdx = latestInput.x - prev.x
            let pdy = latestInput.y - prev.y
            let pdist = hypot(pdx, pdy)
            if pdist > 0 {
                let dot = dx * pdx + dy * pdy
                if dot > dist * pdist * collinearCosineThreshold && windowPoints.count >= 2 {
                    windowPoints[windowPoints.count - 1] = point
                    latestInput = point
                    return
                }
            }
        }

        previousInput = latestInput
        latestInput = point
        windowPoints.append(point)

        while windowPoints.count >= 4 {
            let p1 = windowPoints[1]
            let p2 = windowPoints[2]
            let p3 = windowPoints[3]

            let c1 = CGPoint(x: (2.0 * p1.x + p2.x) / 3.0, y: (2.0 * p1.y + p2.y) / 3.0)
            let c2 = CGPoint(x: (p1.x + 2.0 * p2.x) / 3.0, y: (p1.y + 2.0 * p2.y) / 3.0)
            let end = CGPoint(x: (p1.x + 4.0 * p2.x + p3.x) / 6.0, y: (p1.y + 4.0 * p2.y + p3.y) / 6.0)
            committedPath.addCurve(to: end, control1: c1, control2: c2)
            windowPoints.removeFirst()
        }
    }

    public func makePath() -> CGPath {
        guard let copy = committedPath.mutableCopy() else {
            return CGMutablePath()
        }
        if windowPoints.count == 3 {
            let p1 = windowPoints[1]
            let p2 = windowPoints[2]
            let c1 = CGPoint(x: (2.0 * p1.x + p2.x) / 3.0, y: (2.0 * p1.y + p2.y) / 3.0)
            let c2 = CGPoint(x: (p1.x + 2.0 * p2.x) / 3.0, y: (p1.y + 2.0 * p2.y) / 3.0)
            copy.addCurve(to: p2, control1: c1, control2: c2)
        } else if let last = windowPoints.last {
            copy.addLine(to: last)
        }
        return copy
    }
}

public enum GeometryBuilder {
    public static func boundingRect(from start: CGPoint, to end: CGPoint, square: Bool) -> CGRect {
        var dx = end.x - start.x
        var dy = end.y - start.y
        if square {
            let side = max(abs(dx), abs(dy))
            dx = dx >= 0 ? side : -side
            dy = dy >= 0 ? side : -side
        }
        let originX = dx >= 0 ? start.x : start.x + dx
        let originY = dy >= 0 ? start.y : start.y + dy
        return CGRect(x: originX, y: originY, width: abs(dx), height: abs(dy))
    }

    public static func roundedRectPath(in rect: CGRect, cornerRatio: CGFloat = 0.08) -> CGPath {
        let radius = min(14.0, min(rect.width, rect.height) * cornerRatio)
        return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    public static func ellipsePath(in rect: CGRect) -> CGPath {
        CGPath(ellipseIn: rect, transform: nil)
    }

    public static func straightLinePath(from start: CGPoint, to end: CGPoint) -> CGPath {
        let path = CGMutablePath()
        path.move(to: start)
        path.addLine(to: end)
        return path
    }

    public static func arrowPath(from start: CGPoint, to end: CGPoint, strokeWidth: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: start)
        path.addLine(to: end)

        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = hypot(dx, dy)
        guard length > 2.0 else { return path }

        let angle = atan2(dy, dx)
        let headLength = max(14.0, min(36.0, strokeWidth * 3.8))
        let spread: CGFloat = .pi / 6.5

        let wing1 = CGPoint(
            x: end.x - headLength * cos(angle - spread),
            y: end.y - headLength * sin(angle - spread)
        )
        let wing2 = CGPoint(
            x: end.x - headLength * cos(angle + spread),
            y: end.y - headLength * sin(angle + spread)
        )

        path.move(to: wing1)
        path.addLine(to: end)
        path.addLine(to: wing2)
        return path
    }
}

public enum GradientPalette {
    public static let presets: [[NSColor]] = [
        [NSColor(srgbRed: 1.00, green: 0.32, blue: 0.42, alpha: 1), NSColor(srgbRed: 1.00, green: 0.68, blue: 0.20, alpha: 1)],
        [NSColor(srgbRed: 0.15, green: 0.78, blue: 0.85, alpha: 1), NSColor(srgbRed: 0.35, green: 0.45, blue: 1.00, alpha: 1)],
        [NSColor(srgbRed: 0.65, green: 0.28, blue: 0.96, alpha: 1), NSColor(srgbRed: 0.98, green: 0.35, blue: 0.65, alpha: 1)],
        [NSColor(srgbRed: 0.18, green: 0.84, blue: 0.56, alpha: 1), NSColor(srgbRed: 0.14, green: 0.58, blue: 0.96, alpha: 1)],
        [NSColor(srgbRed: 1.00, green: 0.52, blue: 0.18, alpha: 1), NSColor(srgbRed: 0.92, green: 0.18, blue: 0.52, alpha: 1)]
    ]

    public static func makeLayer(bounds: CGRect, mask: CALayer, paletteIndex: Int? = nil) -> CAGradientLayer {
        let index = paletteIndex ?? Int.random(in: 0..<presets.count)
        let pair = presets[index % presets.count]
        let layer = CAGradientLayer()
        layer.frame = bounds
        layer.colors = pair.map(\.cgColor)
        layer.startPoint = CGPoint(x: 0, y: 0)
        layer.endPoint = CGPoint(x: 1, y: 1)
        layer.mask = mask
        return layer
    }
}
