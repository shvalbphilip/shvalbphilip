import SwiftUI

/// Semantic design tokens. Screens use these names only; raw colour values live in the asset catalog
/// (each colour set has a light and a dark variant).
enum Theme {
    enum Colors {
        static let bg = Color("BgPrimary")
        static let surface = Color("SurfaceRaised")
        static let textPrimary = Color("TextPrimary")
        static let textSecondary = Color("TextSecondary")
        /// Primary action fill, links and selected controls.
        static let action = Color("Action")
        /// Text and icons on top of `action`.
        static let onAction = Color("OnAction")
        static let sage = Color("SurfaceSage")
        static let lilac = Color("SurfaceLilac")
        static let peach = Color("SurfacePeach")
        static let danger = Color("Danger")
        static let border = Color("Border")
        /// Edge of inputs and unselected controls: at least 3:1 against paper and raised surfaces.
        static let borderStrong = Color("BorderStrong")
        /// Swipe-action fills. The system draws their labels in white, so these stay dark in both appearances.
        static let swipeAction = Color("SwipeAction")
        static let swipeNeutral = Color("SwipeNeutral")
    }

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 36
    }

    enum Radius {
        static let card: CGFloat = 26
        static let control: CGFloat = 16
        static let chip: CGFloat = 12
    }

    /// System fonts only (they cover Hebrew and scale with Dynamic Type). Rounded design for headings gives the soft voice.
    enum Fonts {
        static let screenTitle = Font.system(.largeTitle, design: .rounded).weight(.semibold)
        static let hero = Font.system(.title2, design: .rounded).weight(.semibold)
        static let cardTitle = Font.system(.headline, design: .rounded)
        static let body = Font.body
        static let label = Font.subheadline.weight(.medium)
        static let caption = Font.footnote
    }

    /// Minimum comfortable touch target.
    static let minTap: CGFloat = 48

    /// The one spring used for the card reveal and other state changes.
    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.86)

    /// Motion that respects Reduce Motion: a short fade instead of movement.
    static func motion(reduce: Bool) -> Animation { reduce ? .easeInOut(duration: 0.15) : spring }
}

// MARK: Shared building blocks

struct RegaCard: ViewModifier {
    var tint: Color = Theme.Colors.surface
    var padding: CGFloat = Theme.Space.l

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .strokeBorder(Theme.Colors.border.opacity(0.6), lineWidth: 1)
            )
    }
}

extension View {
    func regaCard(tint: Color = Theme.Colors.surface, padding: CGFloat = Theme.Space.l) -> some View {
        modifier(RegaCard(tint: tint, padding: padding))
    }

    /// Paper background for a whole screen or sheet.
    func regaScreen() -> some View {
        background(Theme.Colors.bg.ignoresSafeArea())
    }
}

/// Filled main action. One per screen.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(isEnabled ? Theme.Colors.onAction : Theme.Colors.textSecondary)
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)
            .frame(maxWidth: .infinity, minHeight: Theme.minTap)
            // Disabled stays readable: a quiet fill with secondary text, not a faded copy of the action.
            .background(isEnabled ? Theme.Colors.action : Theme.Colors.border,
                        in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

/// Tinted secondary action.
struct QuietButtonStyle: ButtonStyle {
    var tint: Color = Theme.Colors.sage
    var foreground: Color = Theme.Colors.textPrimary
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(foreground)
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)
            .frame(minHeight: Theme.minTap)
            .background(tint, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
    }
}

/// Text-only action ("אחר כך", "עריכת ההיסטוריה"): action colour, full-size touch target.
struct TextButtonStyle: ButtonStyle {
    var foreground: Color = Theme.Colors.action
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Fonts.label)
            .multilineTextAlignment(.leading)
            .foregroundStyle(foreground)
            .frame(minWidth: 44, minHeight: Theme.minTap, alignment: .leading)
            .contentShape(Rectangle())
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.45)
    }
}

/// Selectable chip (time budget, filters). Selection is shown by fill and by a checkmark trait for VoiceOver.
struct ChipButton: View {
    let title: LocalizedStringKey
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.Fonts.label)
                .foregroundStyle(isSelected ? Theme.Colors.onAction : Theme.Colors.textPrimary)
                .padding(.horizontal, Theme.Space.l)
                .frame(minHeight: 44)
                .background(isSelected ? Theme.Colors.action : Theme.Colors.surface,
                            in: Capsule(style: .continuous))
                .overlay(Capsule(style: .continuous).strokeBorder(Theme.Colors.borderStrong, lineWidth: isSelected ? 0 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Small uppercase-free section label ("איפה עצרתי", "המקור").
struct SectionLabel: View {
    let title: LocalizedStringKey
    var systemImage: String?

    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            if let systemImage { Image(systemName: systemImage).imageScale(.small) }
            Text(title)
        }
        .font(Theme.Fonts.caption.weight(.semibold))
        .foregroundStyle(Theme.Colors.textSecondary)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Text field surface shared by sheets.
struct RegaFieldBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Theme.Space.m)
            .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                .strokeBorder(Theme.Colors.borderStrong, lineWidth: 1))
    }
}

extension View {
    func regaField() -> some View { modifier(RegaFieldBackground()) }
}
