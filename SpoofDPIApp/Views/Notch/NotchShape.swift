import SwiftUI

/// Top-attached organic MacBook notch silhouette with concave top ears and continuous convex bottom corners.
struct NotchShape: Shape {
    var topCornerRadius: CGFloat
    var bottomCornerRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topCornerRadius, bottomCornerRadius) }
        set {
            topCornerRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let topR = min(max(topCornerRadius, 0), w / 4, h / 2)
        let botR = min(max(bottomCornerRadius, 0), (w - 2 * topR) / 2, h - topR)
        let k: CGFloat = 0.6

        var path = Path()
        // Top-left outer flare point (flush with screen top bezel)
        path.move(to: CGPoint(x: 0, y: 0))

        // Top-left concave ear flowing into left body wall
        path.addCurve(
            to: CGPoint(x: topR, y: topR),
            control1: CGPoint(x: topR * k, y: 0),
            control2: CGPoint(x: topR, y: topR * (1 - k))
        )

        // Left vertical wall
        path.addLine(to: CGPoint(x: topR, y: h - botR))

        // Bottom-left convex corner
        path.addCurve(
            to: CGPoint(x: topR + botR, y: h),
            control1: CGPoint(x: topR, y: h - botR * (1 - k)),
            control2: CGPoint(x: topR + botR * (1 - k), y: h)
        )

        // Bottom edge
        path.addLine(to: CGPoint(x: w - topR - botR, y: h))

        // Bottom-right convex corner
        path.addCurve(
            to: CGPoint(x: w - topR, y: h - botR),
            control1: CGPoint(x: w - topR - botR * (1 - k), y: h),
            control2: CGPoint(x: w - topR, y: h - botR * (1 - k))
        )

        // Right vertical wall
        path.addLine(to: CGPoint(x: w - topR, y: topR))

        // Top-right concave ear flaring back to screen top bezel
        path.addCurve(
            to: CGPoint(x: w, y: 0),
            control1: CGPoint(x: w - topR, y: topR * (1 - k)),
            control2: CGPoint(x: w - topR * k, y: 0)
        )

        path.closeSubpath()
        return path
    }
}
