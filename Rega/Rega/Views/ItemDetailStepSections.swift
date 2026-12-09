import SwiftUI
import SwiftData

// MARK: 3. The one next step

struct ItemNextStepSection: View {
    let item: Item
    let onComplete: () -> Void
    let onEdit: () -> Void
    let onSuggest: () -> Void
    let onFinish: () -> Void
    let onReopen: () -> Void
    let onMakeActionable: () -> Void
    @Environment(\.openURL) private var openURL

    private var sourceLink: URL? {
        guard let first = item.sortedSources.first, first.kind == .link else { return nil }
        return first.url
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if item.status == .done {
                doneBody
            } else if item.isReference {
                referenceBody
            } else if item.hasNextStep {
                stepBody
            } else {
                emptyBody
            }
        }
        .regaCard(tint: Theme.Colors.sage)
    }

    private var doneBody: some View {
        Group {
            Label("הושלם", systemImage: "checkmark.circle.fill")
                .font(Theme.Fonts.cardTitle)
                .foregroundStyle(Theme.Colors.textPrimary)
            if let completed = item.completedAt {
                Text(completed, format: .dateTime.day().month().year())
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            Button("פתיחה מחדש", action: onReopen)
                .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
                .accessibilityIdentifier("detail.reopen")
        }
    }

    private var referenceBody: some View {
        Group {
            SectionLabel(title: "לעיון בלבד", systemImage: "book")
            Text("שמור כדי לחזור ולקרוא. לא צריך צעד הבא.")
                .font(Theme.Fonts.body)
                .foregroundStyle(Theme.Colors.textPrimary)
            Button("להפוך לפריט עם צעד הבא", action: onMakeActionable)
                .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
        }
    }

    private var stepBody: some View {
        Group {
            SectionLabel(title: "הצעד הבא", systemImage: "arrow.forward.circle")
            Text(item.nextStep)
                .font(Theme.Fonts.hero)
                .foregroundStyle(Theme.Colors.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("detail.nextStep")
            if let minutes = item.nextStepMinutes {
                Text("כ־\(minutes) דק׳")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            Button("סיימתי את הצעד", action: onComplete)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("detail.completeStep")
            ItemFlowLayout(spacing: Theme.Space.s) {
                Button("עריכה", action: onEdit)
                    .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
                    .accessibilityIdentifier("detail.editStep")
                if let link = sourceLink {
                    Button("לפתוח את הקישור") { openURL(link) }
                        .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
                }
            }
        }
    }

    private var emptyBody: some View {
        Group {
            SectionLabel(title: "הצעד הבא", systemImage: "arrow.forward.circle")
            Button(action: onEdit) {
                HStack {
                    Text("מה הצעד הבא?")
                        .font(Theme.Fonts.body)
                        .foregroundStyle(Theme.Colors.textSecondary)
                    Spacer(minLength: Theme.Space.s)
                    Image(systemName: "plus")
                        .foregroundStyle(Theme.Colors.action)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 24)
                .regaField()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("detail.editStep")
            ItemFlowLayout(spacing: Theme.Space.s) {
                if AIService.shared.activeProvider != nil, !item.combinedSourceText.trimmed.isEmpty {
                    Button("הצעה לצעד הבא", action: onSuggest)
                        .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
                }
                Button("לסיים את הפריט", action: onFinish)
                    .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
                    .accessibilityIdentifier("detail.finish")
            }
        }
    }
}

// MARK: 4. The source

struct ItemSourcesSection: View {
    let item: Item
    let onAdd: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(AudioPlayer.self) private var player: AudioPlayer?
    @State private var sourceToDelete: SourceEntry?

    var body: some View {
        let sources = item.sortedSources
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionLabel(title: "המקור", systemImage: "doc.text")
            if sources.isEmpty {
                Text("אין כאן חומר מקור.")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            ForEach(sources) { entry in
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    SourceRow(entry: entry, compact: false)
                    HStack {
                        Text(entry.createdAt, format: .dateTime.day().month().hour().minute())
                            .font(Theme.Fonts.caption)
                            .foregroundStyle(Theme.Colors.textSecondary)
                        Spacer(minLength: Theme.Space.s)
                        Menu {
                            Button("מחיקת המקור", systemImage: "trash", role: .destructive) { sourceToDelete = entry }
                        } label: {
                            Image(systemName: "ellipsis")
                                .foregroundStyle(Theme.Colors.textSecondary)
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(Text("פעולות על המקור"))
                    }
                }
                .regaCard(padding: Theme.Space.m)
                .contextMenu {
                    Button("מחיקת המקור", systemImage: "trash", role: .destructive) { sourceToDelete = entry }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("detail.source")
            }
            Button(action: onAdd) {
                Label("להוסיף חומר", systemImage: "plus")
            }
            .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
            .accessibilityIdentifier("detail.addSource")
        }
        .confirmationDialog("למחוק את המקור הזה? אי אפשר לבטל מחיקה.", isPresented: Binding(
            get: { sourceToDelete != nil },
            set: { if !$0 { sourceToDelete = nil } }
        ), titleVisibility: .visible) {
            Button("מחיקה", role: .destructive) {
                if let entry = sourceToDelete {
                    player?.stop()
                    model.attempt { try model.store.deleteSource(entry) }
                }
                sourceToDelete = nil
            }
            Button("ביטול", role: .cancel) { sourceToDelete = nil }
        }
    }
}
