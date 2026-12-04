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

/// Widget palette. Kept separate from the app theme so this file builds inside the widget extension on its own.
enum GlancePalette {
    static let backTop = Color(red: 0.043, green: 0.149, blue: 0.188)
    static let backBottom = Color(red: 0.024, green: 0.078, blue: 0.106)
    static let vessel = Color(red: 0.086, green: 0.239, blue: 0.290)
    static func liquid(_ s: BudgetStatus) -> [Color] {
        switch s {
        case .good: return [Color(red: 0.357, green: 0.906, blue: 0.769), Color(red: 0.078, green: 0.722, blue: 0.690)]
        case .low: return [Color(red: 1, green: 0.820, blue: 0.400), Color(red: 1, green: 0.541, blue: 0.239)]
        case .over: return [Color(red: 1, green: 0.557, blue: 0.447), Color(red: 0.910, green: 0.271, blue: 0.420)]
        }
    }
    static var background: LinearGradient { LinearGradient(colors: [backTop, backBottom], startPoint: .top, endPoint: .bottom) }
}

/// A still drop filled to today's level. Widgets can't animate continuously, so this is the calm version of the hero.
struct GlanceDrop: View {
    var fill: Double
    var status: BudgetStatus
    var body: some View {
        GeometryReader { g in
            let f = min(1, max(0, fill))
            DropShape().fill(GlancePalette.vessel)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(LinearGradient(colors: GlancePalette.liquid(status), startPoint: .top, endPoint: .bottom))
                        .frame(height: g.size.height * 0.8 * f)
                }
                .clipShape(DropShape())
                .overlay(DropShape().stroke(Color.white.opacity(0.55), lineWidth: 1.5))
        }
        .aspectRatio(0.79, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

struct GlanceSmallView: View {
    let model: GlanceModel
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top) {
                Text(model.title).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.75))
                Spacer(minLength: 4)
                GlanceDrop(fill: model.fill, status: model.status).frame(height: 44)
            }
            Spacer(minLength: 0)
            Text(model.amount)
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.5).lineLimit(1)
                .privacySensitive()
            Text(model.detail).font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(0.7)).lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .environment(\.layoutDirection, model.hebrew ? .rightToLeft : .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.spoken)
    }
}

struct GlanceMediumView: View {
    let model: GlanceModel
    /// Where the "+" leads. The widget passes its deep link; previews and tests pass nil.
    var addURL: URL?
    var body: some View {
        HStack(spacing: 14) {
            GlanceDrop(fill: model.fill, status: model.status).frame(maxHeight: 104)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.title).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.75))
                Text(model.amount)
                    .font(.system(size: 36, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.5).lineLimit(1)
                    .privacySensitive()
                Text(model.detail).font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                Spacer(minLength: 2)
                if !model.cycleLine.isEmpty {
                    Text(model.cycleLine).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.9)).lineLimit(1).privacySensitive()
                }
                if !model.daysLine.isEmpty {
                    Text(model.daysLine).font(.caption2).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.spoken)
            Spacer(minLength: 0)
            if let addURL, model.hasData {
                Link(destination: addURL) {
                    Image(systemName: "plus")
                        .font(.title3.weight(.bold)).foregroundStyle(GlancePalette.backBottom)
                        .frame(width: 44, height: 44)
                        .background(LinearGradient(colors: GlancePalette.liquid(.good), startPoint: .top, endPoint: .bottom), in: Circle())
                }
                .accessibilityLabel(model.hebrew ? "הוספת הוצאה" : "Add expense")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .environment(\.layoutDirection, model.hebrew ? .rightToLeft : .leftToRight)
    }
}

/// Lock Screen, circular: the day's allowance as a gauge.
struct GlanceCircularView: View {
    let model: GlanceModel
    var body: some View {
        Gauge(value: min(1, max(0, model.fill))) {
            Image(systemName: "drop.fill")
        } currentValueLabel: {
            Text(model.hide ? "•" : model.amount.filter { $0.isNumber || $0 == "," || $0 == "—" })
                .minimumScaleFactor(0.5).privacySensitive()
        }
        .gaugeStyle(.accessoryCircular)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.spoken)
    }
}

/// Lock Screen, rectangular.
struct GlanceRectangularView: View {
    let model: GlanceModel
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Label(model.title, systemImage: "drop.fill").font(.caption.weight(.semibold))
            Text(model.amount).font(.system(.title2, design: .rounded, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6).privacySensitive()
            Text(model.hasData ? model.daysLine : model.detail).font(.caption2).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.layoutDirection, model.hebrew ? .rightToLeft : .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.spoken)
    }
}
