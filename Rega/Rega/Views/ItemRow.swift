import SwiftUI

/// One item in "הדברים שלי": a card that opens the item, with a visible menu for the same
/// actions the swipe gestures offer.
struct ItemRow<MenuContent: View>: View {
    let item: Item
    /// Shown while searching across all filters, so it is clear where a result lives.
    let statusTag: LocalizedStringKey?
    let isPinned: Bool
    let open: () -> Void
    let menu: () -> MenuContent

    init(item: Item, statusTag: LocalizedStringKey?, isPinned: Bool,
         open: @escaping () -> Void, @ViewBuilder menu: @escaping () -> MenuContent) {
        self.item = item
        self.statusTag = statusTag
        self.isPinned = isPinned
        self.open = open
        self.menu = menu
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text(item.title)
                        .font(Theme.Fonts.cardTitle)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .lineLimit(2)
                    stepLine
                    if hasMeta {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: Theme.Space.m) { meta }
                            VStack(alignment: .leading, spacing: Theme.Space.xs) { meta }
                        }
                        .font(Theme.Fonts.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(.vertical, Theme.Space.l)
                .padding(.leading, Theme.Space.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("items.row")

            Menu {
                menu()
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .frame(minWidth: Theme.minTap, minHeight: Theme.minTap)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("פעולות")
            .padding(.top, Theme.Space.xs)
        }
        .regaCard(padding: 0)
    }

    // MARK: Pieces

    @ViewBuilder
    private var stepLine: some View {
        if item.hasNextStep {
            Label {
                Text(item.nextStep).lineLimit(2)
            } icon: {
                Image(systemName: "arrow.forward")
                    .imageScale(.small)
                    .accessibilityLabel("צעד הבא")
            }
            .font(Theme.Fonts.body)
            .foregroundStyle(Theme.Colors.textSecondary)
        } else if item.isReference {
            tag("לעיון", tint: Theme.Colors.lilac)
        }
    }

    private var sourceKinds: [SourceKind] {
        let present = Set(item.sources.map(\.kindRaw))
        return [SourceKind.text, .link, .image, .audio].filter { present.contains($0.rawValue) }
    }

    /// A reminder that already fired is history, not something to show on the row.
    private var futureReminder: Date? {
        guard let at = item.reminderAt, at > Date.now else { return nil }
        return at
    }

    private var hasMeta: Bool {
        item.isDemo || statusTag != nil || isPinned || item.status == .waiting
            || futureReminder != nil || !sourceKinds.isEmpty
    }

    @ViewBuilder
    private var meta: some View {
        if item.isDemo || statusTag != nil || isPinned {
            HStack(spacing: Theme.Space.s) {
                if item.isDemo { tag("דוגמה", tint: Theme.Colors.peach) }
                if let statusTag { tag(statusTag, tint: Theme.Colors.sage) }
                if isPinned {
                    Image(systemName: "pin.fill")
                        .accessibilityLabel("נעוץ להיום")
                }
            }
        }
        if item.status == .waiting {
            if let until = item.waitingUntil {
                Label {
                    Text("בהמתנה עד \(until, format: Date.FormatStyle.dateTime.day().month())")
                } icon: {
                    Image(systemName: "hourglass").accessibilityHidden(true)
                }
            } else if statusTag == nil {
                Label {
                    Text("בהמתנה")
                } icon: {
                    Image(systemName: "hourglass").accessibilityHidden(true)
                }
            }
        }
        if let reminder = futureReminder {
            Label {
                Text(reminder, format: Date.FormatStyle.dateTime.day().month().hour().minute())
            } icon: {
                Image(systemName: "bell").accessibilityLabel("תזכורת")
            }
        }
        if !sourceKinds.isEmpty {
            HStack(spacing: Theme.Space.s) {
                ForEach(sourceKinds, id: \.rawValue) { kind in
                    Image(systemName: symbol(for: kind))
                        .accessibilityLabel(name(for: kind))
                }
            }
        }
    }

    private func tag(_ title: LocalizedStringKey, tint: Color) -> some View {
        Text(title)
            .font(Theme.Fonts.caption.weight(.medium))
            .foregroundStyle(Theme.Colors.textPrimary)
            .padding(.horizontal, Theme.Space.s)
            .padding(.vertical, 2)
            .background(tint, in: Capsule(style: .continuous))
    }

    private func symbol(for kind: SourceKind) -> String {
        switch kind {
        case .text: return "doc.text"
        case .link: return "link"
        case .image: return "photo"
        case .audio: return "waveform"
        }
    }

    private func name(for kind: SourceKind) -> LocalizedStringKey {
        switch kind {
        case .text: return "טקסט"
        case .link: return "קישור"
        case .image: return "תמונה"
        case .audio: return "הקלטה"
        }
    }
}
