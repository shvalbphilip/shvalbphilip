import SwiftUI
import SwiftData
import UIKit

/// "עכשיו": one thing to get back to, with what was already decided and the material in front of you.
struct NowView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var items: [Item]
    /// Minutes the user has right now; nil means no limit. Not persisted on purpose.
    @State private var budget: Int?
    /// Bumped when time may have moved on (back to the foreground, midnight, clock change), so the
    /// recommendation is worked out again: a waiting date may have arrived, yesterday's pin has expired.
    @State private var clockTick = 0
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let _ = clockTick
        let result = NowEngine.recommend(items.map(\.nowCandidate), availableMinutes: budget, now: .now)
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                if !items.isEmpty { timeChooser }
                Group {
                    if let pick = result.primary, let item = lookup(pick) {
                        NowPrimaryCard(item: item, pick: pick)
                            .id(item.id)
                        alternatives(result.alternatives)
                        hiddenLine(result.hiddenByTime)
                    } else {
                        emptyState(hiddenByTime: result.hiddenByTime)
                    }
                }
                .padding(.horizontal, Theme.Space.l)
            }
            .padding(.top, Theme.Space.s)
            .padding(.bottom, Theme.Space.l)
        }
        .regaScreen()
        .navigationTitle("עכשיו")
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { clockTick += 1 }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            clockTick += 1
        }
    }

    private func lookup(_ pick: NowPick) -> Item? {
        items.first { $0.id == pick.id }
    }

    // MARK: Time chooser

    private var timeChooser: some View {
        // Wraps instead of scrolling sideways, so the selected option is always on screen.
        ItemFlowLayout(spacing: Theme.Space.s) {
            Text("יש לי")
                .font(Theme.Fonts.label)
                .foregroundStyle(Theme.Colors.textSecondary)
                .padding(.trailing, Theme.Space.xs)
                .frame(minHeight: 44)
            chip("5 דק׳", minutes: 5, id: "now.time.5")
            chip("10 דק׳", minutes: 10, id: "now.time.10")
            chip("25 דק׳", minutes: 25, id: "now.time.25")
            chip("בלי הגבלה", minutes: nil, id: "now.time.any")
        }
        .padding(.horizontal, Theme.Space.l)
    }

    private func chip(_ title: LocalizedStringKey, minutes: Int?, id: String) -> some View {
        ChipButton(title: title, isSelected: budget == minutes) {
            withAnimation(Theme.motion(reduce: reduceMotion)) { budget = minutes }
        }
        .accessibilityIdentifier(id)
    }

    // MARK: Alternatives

    @ViewBuilder
    private func alternatives(_ picks: [NowPick]) -> some View {
        if !picks.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionLabel(title: "או אולי")
                    .padding(.horizontal, Theme.Space.xs)
                ForEach(picks, id: \.id) { pick in
                    if let item = lookup(pick) {
                        NowAlternativeRow(item: item, pick: pick) { model.open(item.id) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func hiddenLine(_ count: Int) -> some View {
        if count > 0 {
            Group {
                if count == 1 {
                    Text("צעד אחד ארוך יותר מהזמן שבחרת")
                } else {
                    Text("\(count) צעדים ארוכים יותר מהזמן שבחרת")
                }
            }
            .font(Theme.Fonts.caption)
            .foregroundStyle(Theme.Colors.textSecondary)
            .padding(.horizontal, Theme.Space.xs)
        }
    }

    // MARK: Empty states

    @ViewBuilder
    private func emptyState(hiddenByTime: Int) -> some View {
        if items.isEmpty {
            EmptyStateCard(symbol: "leaf", tint: Theme.Colors.sage,
                           title: "מה היית רוצה להמשיך?",
                           message: "אפשר לשמור כאן דבר אחד שחשוב לך לחזור אליו — מחשבה, קישור, צילום או הקלטה. כשיהיה לך רגע פנוי, הוא יחכה כאן עם ההקשר.",
                           identifier: "now.empty") {
                Button("לשמור משהו") { model.showCapture = true }
                    .buttonStyle(PrimaryButtonStyle())
            }
        } else if hiddenByTime > 0 {
            EmptyStateCard(symbol: "hourglass", tint: Theme.Colors.lilac,
                           title: "אין צעד שמתאים לזמן הזה",
                           message: "הצעדים הפתוחים שלך ארוכים יותר מהזמן שבחרת. אפשר לבחור זמן אחר או להסיר את ההגבלה.",
                           identifier: "now.empty") {
                Button("בלי הגבלה") {
                    withAnimation(Theme.motion(reduce: reduceMotion)) { budget = nil }
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        } else {
            EmptyStateCard(symbol: "tray", tint: Theme.Colors.peach,
                           title: "אין כרגע צעד פתוח",
                           message: "אפשר להגדיר צעד הבא לאחד הפריטים, והוא יופיע כאן.",
                           identifier: "now.empty") {
                Button("לדברים שלי") { model.tab = .items }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
    }
}

// MARK: Shared wording

private func reasonText(_ reason: NowReason) -> LocalizedStringKey {
    switch reason {
    case .pinnedToday: return "נעצת להיום"
    case .overdue: return "המועד שקבעת עבר"
    case .dueToday: return "קבעת את זה להיום"
    case .dueSoon: return "המועד שקבעת מתקרב"
    case .backFromWaiting: return "הגיע המועד שקבעת לחזור לזה"
    case .recent: return "עודכן לאחרונה"
    }
}

private func reasonSymbol(_ reason: NowReason) -> String {
    switch reason {
    case .pinnedToday: return "pin.fill"
    case .overdue, .dueToday, .dueSoon: return "calendar"
    case .backFromWaiting: return "arrow.uturn.backward"
    case .recent: return "clock.arrow.circlepath"
    }
}

// MARK: Primary card

private struct NowPrimaryCard: View {
    let item: Item
    let pick: NowPick

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    /// Open from the start: nothing moves under the thumb after the card appears.
    @State private var showContext = true

    private var decision: ProgressNote? { item.latestDecision }
    private var stop: ProgressNote? { item.latestStop }
    private var source: SourceEntry? { item.sortedSources.first }
    private var hasContext: Bool { decision != nil || stop != nil || source != nil }
    private var isPinned: Bool { model.store.isPinnedToday(item) }

    private var linkURL: URL? {
        guard let source, source.kind == .link else { return nil }
        return source.url
    }

    private var contextTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96, anchor: .top))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                reasonLine
                Text(item.title)
                    .font(Theme.Fonts.hero)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            stepBlock
            actions
            if hasContext {
                // The toggle sits above what it reveals, and the actions above both, so they never move.
                contextToggle
                if showContext {
                    contextBlock.transition(contextTransition)
                }
            }
        }
        .regaCard(tint: Theme.Colors.sage, padding: Theme.Space.xl)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("now.primaryCard")
    }

    private var reasonLine: some View {
        HStack(spacing: Theme.Space.s) {
            Label(reasonText(pick.reason), systemImage: reasonSymbol(pick.reason))
                .font(Theme.Fonts.caption.weight(.medium))
                .foregroundStyle(Theme.Colors.textSecondary)
                .accessibilityIdentifier("now.reason")
            if item.isDemo {
                Text("דוגמה")
                    .font(Theme.Fonts.caption.weight(.medium))
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .padding(.horizontal, Theme.Space.s)
                    .padding(.vertical, 2)
                    .background(Theme.Colors.peach, in: Capsule(style: .continuous))
            }
        }
    }

    /// Always visible, and above the part that opens, so it never moves.
    private var stepBlock: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel(title: "הצעד הבא", systemImage: "arrow.forward")
            Text(item.nextStep)
                .font(.title3.weight(.medium))
                .foregroundStyle(Theme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let minutes = item.nextStepMinutes {
                Text("כ־\(minutes) דק׳, כפי שהגדרת")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            } else if pick.durationUnknown {
                Text("לא הוגדר משך לצעד הזה")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .padding(Theme.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
    }

    private var contextBlock: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            if let decision {
                markerBlock(title: "מה החלטתי", systemImage: "checkmark.seal", text: decision.text)
            }
            if let stop {
                markerBlock(title: "איפה עצרתי", systemImage: "bookmark", text: stop.text)
            }
            if let source {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    SectionLabel(title: "המקור", systemImage: "paperclip")
                    SourceRow(entry: source, compact: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func markerBlock(title: LocalizedStringKey, systemImage: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            SectionLabel(title: title, systemImage: systemImage)
            Text(text)
                .font(Theme.Fonts.body)
                .foregroundStyle(Theme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, Theme.Space.m)
        .overlay(alignment: .leading) {
            Capsule(style: .continuous).fill(Theme.Colors.lilac).frame(width: 4)
        }
    }

    private var toggleTitle: LocalizedStringKey { showContext ? "להסתיר" : "להציג איפה עצרתי" }

    private var contextToggle: some View {
        Button {
            withAnimation(Theme.motion(reduce: reduceMotion)) { showContext.toggle() }
        } label: {
            Label(toggleTitle, systemImage: showContext ? "chevron.up" : "chevron.down")
                .font(Theme.Fonts.label)
                .foregroundStyle(Theme.Colors.action)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Button("להמשיך מכאן") { model.open(item.id) }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("now.primaryAction")
            ItemFlowLayout(spacing: Theme.Space.s) { secondaryActions }
        }
    }

    @ViewBuilder
    private var secondaryActions: some View {
        if let linkURL {
            // Opening the link is only that; nothing is marked as done.
            Button { openURL(linkURL) } label: {
                Label("לפתוח את הקישור", systemImage: "arrow.up.forward.square")
            }
            .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
        }
        Button { completeStep() } label: {
            Label("סיימתי את הצעד", systemImage: "checkmark.circle")
        }
        .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
        .accessibilityIdentifier("now.completeStep")
        Button { togglePin() } label: {
            Label(pinTitle, systemImage: isPinned ? "pin.slash" : "pin")
        }
        .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
    }

    private var pinTitle: LocalizedStringKey { isPinned ? "הסרת נעיצה" : "נעיצה להיום" }

    private func togglePin() {
        let pinned = isPinned
        model.attempt { try model.store.setPinnedToday(item, !pinned) }
    }

    private func completeStep() {
        let id = item.id
        model.attempt {
            guard let undo = try model.store.completeStep(item) else { return }
            // The item screen picks these up and asks "what now?", with the undo at hand.
            model.pendingAfterStepID = id
            model.pendingAfterStepUndo = undo
            model.say(undo)
            model.hapticSuccess()
            model.open(id)
        }
    }
}

// MARK: Alternative row

private struct NowAlternativeRow: View {
    let item: Item
    let pick: NowPick
    let open: () -> Void
    /// The badge grows with the text so the symbol never outgrows its circle.
    @ScaledMetric(relativeTo: .footnote) private var badge: CGFloat = 32

    var body: some View {
        Button(action: open) {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                Image(systemName: reasonSymbol(pick.reason))
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .frame(width: badge, height: badge)
                    .background(Theme.Colors.lilac, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(item.title)
                        .font(Theme.Fonts.cardTitle)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .lineLimit(2)
                    Text(item.nextStep)
                        .font(Theme.Fonts.body)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .lineLimit(2)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Theme.Space.m) { details }
                        VStack(alignment: .leading, spacing: 2) { details }
                    }
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .regaCard(padding: Theme.Space.l)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("now.alternative")
    }

    @ViewBuilder
    private var details: some View {
        Text(reasonText(pick.reason))
        if let minutes = item.nextStepMinutes {
            Text("כ־\(minutes) דק׳")
        } else if pick.durationUnknown {
            Text("לא הוגדר משך")
        }
    }
}
