import SwiftUI

enum Theme {
    // Light-mode values are dark enough to pass 4.5:1 as text on a white card (and as a fill under white text).
    static let accent = Color(light: 0x0B7F77, dark: 0x3DDBC8)
    static let bgTop = Color(light: 0xEAF7F5, dark: 0x06141B)
    static let bgBottom = Color(light: 0xF7F4EE, dark: 0x0A1F29)
    static let card = Color(light: 0xFFFFFF, dark: 0x11262F)
    static let cardStroke = Color(light: 0xDDEAE8, dark: 0x1D3A45)
    static let vessel = Color(light: 0x0C2A35, dark: 0x0A222C)
    static let subtle = Color(light: 0x5B6F78, dark: 0x9DB4BC)
    static let good = Color(light: 0x0A7F76, dark: 0x19C8B9)
    static let warn = Color(light: 0xB25E00, dark: 0xFFAA33)
    static let bad = Color(light: 0xD12B45, dark: 0xFF5C6C)

    static func liquid(_ s: BudgetStatus) -> [Color] {
        switch s {
        case .good: return [Color(hex: 0x5BE7C4), Color(hex: 0x14B8B0)]
        case .low: return [Color(hex: 0xFFD166), Color(hex: 0xFF8A3D)]
        case .over: return [Color(hex: 0xFF8E72), Color(hex: 0xE8456B)]
        }
    }
    static func statusColor(_ s: BudgetStatus) -> Color {
        switch s { case .good: return good; case .low: return warn; case .over: return bad }
    }
}

/// Soft, static two-blob backdrop. Cheap to render; content stays the hero.
struct AppBackground: View {
    var status: BudgetStatus = .good
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom)
            Circle().fill(Theme.statusColor(status).opacity(0.16)).frame(width: 340, height: 340)
                .blur(radius: 90).offset(x: -120, y: -260)
            Circle().fill(Color(hex: 0x6B8CFF).opacity(0.10)).frame(width: 300, height: 300)
                .blur(radius: 100).offset(x: 150, y: 120)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.8), value: status)
    }
}

struct CardModifier: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card.opacity(0.92), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.cardStroke.opacity(0.7), lineWidth: 1))
    }
}

extension View {
    func tipaCard(padding: CGFloat = 16) -> some View { modifier(CardModifier(padding: padding)) }
    func rounded(_ style: Font.TextStyle, _ weight: Font.Weight = .semibold) -> some View {
        font(.system(style, design: .rounded, weight: weight))
    }
}

struct CategoryIcon: View {
    let category: SpendCategory
    var size: CGFloat = 40
    var body: some View {
        Image(systemName: category.symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(category.color)
            .frame(width: size, height: size)
            .background(category.color.opacity(0.16), in: RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct SectionTitle: View {
    let text: String
    var trailing: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).rounded(.title3, .bold)
            Spacer()
            if let trailing { Text(trailing).font(.subheadline).foregroundStyle(Theme.subtle) }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

struct StatChip: View {
    let title: String
    let value: String
    var symbol: String
    var tint: Color = Theme.accent
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).font(.footnote.weight(.bold)).foregroundStyle(tint)
            Text(value).rounded(.headline, .bold).contentTransition(.numericText()).minimumScaleFactor(0.7).lineLimit(1)
            Text(title).font(.caption).foregroundStyle(Theme.subtle).fixedSize(horizontal: false, vertical: true)
        }
        .tipaCard(padding: 12)
        .accessibilityElement(children: .combine)
    }
}

struct ExpenseRow: View {
    let expense: Expense
    var showDate = false
    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: expense.category)
            VStack(alignment: .leading, spacing: 2) {
                Text(expense.displayTitle).font(.body.weight(.medium)).lineLimit(1)
                HStack(spacing: 6) {
                    Text(showDate ? expense.date.formattedShort() : expense.category.name)
                    if expense.isIncome {
                        Label(T("כסף שנכנס", "Money in"), systemImage: "arrow.down.circle").foregroundStyle(Theme.good)
                    } else if expense.isPendingHold {
                        Label(T("פיקדון ממתין", "Pending hold"), systemImage: "hourglass").foregroundStyle(Theme.warn)
                    } else if expense.isReleasedHold {
                        Label(T("שוחרר", "Released"), systemImage: "checkmark.circle").foregroundStyle(Theme.good)
                    }
                }
                .font(.caption).foregroundStyle(Theme.subtle).labelStyle(.titleAndIcon)
            }
            Spacer(minLength: 8)
            Text((expense.isIncome ? "+" : "") + Money.string(expense.amount, decimals: true))
                .rounded(.body, .semibold)
                .strikethrough(expense.isReleasedHold)
                .foregroundStyle(expense.isIncome ? Theme.good : (expense.isCounted ? Color.primary : Theme.subtle))
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct ProgressBar: View {
    var value: Double
    var tint: Color = Theme.accent
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(tint.opacity(0.16))
                Capsule().fill(LinearGradient(colors: [tint.opacity(0.75), tint], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(8, g.size.width * min(1, max(0, value))))
            }
        }
        .frame(height: 8)
        .animation(.spring(duration: 0.6), value: value)
        .accessibilityValue(Text("\(Int(value * 100))%"))
    }
}

struct Chip: View {
    let text: String
    var symbol: String? = nil
    var selected: Bool
    var tint: Color = Theme.accent
    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).font(.caption.weight(.semibold)) }
            Text(text).font(.subheadline.weight(.medium))
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .foregroundStyle(selected ? Color.white : Color.primary)
        .background(selected ? AnyShapeStyle(tint) : AnyShapeStyle(Theme.card.opacity(0.9)), in: Capsule())
        .overlay(Capsule().strokeBorder(selected ? Color.clear : Theme.cardStroke, lineWidth: 1))
        .animation(.snappy(duration: 0.25), value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Numeric text field bound to a Double, tolerant of "," decimals and empty input.
struct AmountField: View {
    let title: String
    @Binding var value: Double
    @State private var text = ""
    var body: some View {
        TextField(title, text: $text)
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .onAppear { text = value == 0 ? "" : Money.plain(value) }
            .onChange(of: text) { _, new in value = QuickParser.number(from: new.trimmingCharacters(in: .whitespaces)) ?? 0 }
            // A form may fill `value` after this field appeared (edit forms load in the parent's onAppear).
            .onChange(of: value) { _, v in
                if (QuickParser.number(from: text.trimmingCharacters(in: .whitespaces)) ?? 0) != v { text = v == 0 ? "" : Money.plain(v) }
            }
    }
}
