import SwiftUI

struct DropShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let r = w / 2
        let cy = h - r
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + cy),
                   control1: CGPoint(x: rect.midX + w * 0.06, y: rect.minY + h * 0.16),
                   control2: CGPoint(x: rect.maxX, y: rect.minY + cy - r * 0.92))
        p.addArc(center: CGPoint(x: rect.midX, y: rect.minY + cy), radius: r,
                 startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        p.addCurve(to: CGPoint(x: rect.midX, y: rect.minY),
                   control1: CGPoint(x: rect.minX, y: rect.minY + cy - r * 0.92),
                   control2: CGPoint(x: rect.midX - w * 0.06, y: rect.minY + h * 0.16))
        p.closeSubpath()
        return p
    }
}

/// The brand element: a glass drop holding today's money as liquid.
/// `fill`, `agitation` and `tilt` are animatable, so level changes and sloshing spring naturally.
struct LiquidDrop: View, Animatable {
    var fill: Double
    var agitation: Double = 0
    var tilt: Double = 0
    var status: BudgetStatus = .good
    var reduceMotion = false

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { AnimatablePair(fill, AnimatablePair(agitation, tilt)) }
        set { fill = newValue.first; agitation = newValue.second.first; tilt = newValue.second.second }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                draw(&ctx, size: size, t: t)
            }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize, t: Double) {
        let rect = CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3)
        let shape = DropShape().path(in: rect)
        let colors = Theme.liquid(status)

        // Vessel body
        ctx.fill(shape, with: .linearGradient(Gradient(colors: [Theme.vessel.opacity(0.86), Theme.vessel]),
                                              startPoint: CGPoint(x: rect.midX, y: rect.minY),
                                              endPoint: CGPoint(x: rect.midX, y: rect.maxY)))

        var inner = ctx
        inner.clip(to: shape)

        let f = min(1, max(0, fill))
        let top = rect.minY + rect.height * 0.20
        let bottom = rect.maxY + 6
        let level = bottom - (bottom - top) * f
        let amp = (reduceMotion ? 0 : 5.0) + agitation * 14
        let slope = tilt * 26

        func wave(phase: Double, speed: Double, ampScale: Double, yOffset: Double) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: rect.minX - 2, y: rect.maxY + 10))
            var x = rect.minX - 2
            while x <= rect.maxX + 2 {
                let rel = (x - rect.midX) / rect.width
                let y = level + yOffset + sin(Double(rel) * 2 * .pi * 1.15 + t * speed + phase) * amp * ampScale + Double(rel) * slope
                p.addLine(to: CGPoint(x: x, y: y))
                x += 3
            }
            p.addLine(to: CGPoint(x: rect.maxX + 2, y: rect.maxY + 10))
            p.closeSubpath()
            return p
        }

        if f > 0.001 || agitation > 0.01 {
            inner.fill(wave(phase: 1.7, speed: 1.1, ampScale: 0.8, yOffset: -5), with: .color(colors[0].opacity(0.45)))
            inner.fill(wave(phase: 0, speed: 1.6, ampScale: 1, yOffset: 0),
                       with: .linearGradient(Gradient(colors: colors),
                                             startPoint: CGPoint(x: rect.midX, y: level - 10),
                                             endPoint: CGPoint(x: rect.midX, y: rect.maxY)))
            // Rising bubbles
            if !reduceMotion && f > 0.12 {
                for i in 0..<6 {
                    let seed = Double(i) * 1.37
                    let prog = (t * (0.10 + 0.03 * Double(i)) + seed).truncatingRemainder(dividingBy: 1)
                    let x = rect.midX + CGFloat(sin(seed * 2.3)) * rect.width * 0.28 + CGFloat(sin(t * 0.9 + seed)) * 4
                    let y = rect.maxY - CGFloat(prog) * (rect.maxY - CGFloat(level))
                    let rad = 2.0 + CGFloat(i % 3) * 1.4
                    let alpha = 0.30 * (1 - prog)
                    inner.fill(Path(ellipseIn: CGRect(x: x - rad, y: y - rad, width: rad * 2, height: rad * 2)),
                               with: .color(.white.opacity(alpha)))
                }
            }
        }

        // Specular highlight + rim
        var hl = inner
        hl.addFilter(.blur(radius: 10))
        hl.fill(Path(ellipseIn: CGRect(x: rect.minX + rect.width * 0.16, y: rect.minY + rect.height * 0.42,
                                       width: rect.width * 0.13, height: rect.height * 0.26)),
                with: .color(.white.opacity(0.22)))
        ctx.stroke(shape, with: .linearGradient(Gradient(colors: [.white.opacity(0.75), colors[0].opacity(0.55), .white.opacity(0.15)]),
                                                startPoint: CGPoint(x: rect.minX, y: rect.minY),
                                                endPoint: CGPoint(x: rect.maxX, y: rect.maxY)),
                   lineWidth: 2)
    }
}
