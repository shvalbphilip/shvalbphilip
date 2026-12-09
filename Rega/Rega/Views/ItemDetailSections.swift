import SwiftUI
import SwiftData

// MARK: 1. What this is

struct ItemHeaderSection: View {
    let item: Item
    @Environment(AppModel.self) private var model
    @State private var isEditing = false
    @State private var draft = ""
    @FocusState private var focused: Bool

    private struct Tag: Identifiable {
        let id: String
        let text: String
        let icon: String
        let tint: Color
    }

    private var tags: [Tag] {
        var result: [Tag] = []
        if item.isDemo {
            result.append(Tag(id: "demo", text: String(localized: "דוגמה"), icon: "sparkles", tint: Theme.Colors.peach))
        }
        if item.status == .done {
            result.append(Tag(id: "done", text: String(localized: "הושלם"), icon: "checkmark", tint: Theme.Colors.sage))
        }
        if item.status == .waiting {
            if let until = item.waitingUntil {
                let day = until.formatted(date: .abbreviated, time: .omitted)
                result.append(Tag(id: "waiting", text: String(localized: "בהמתנה עד \(day)"), icon: "hourglass", tint: Theme.Colors.lilac))
            } else {
                result.append(Tag(id: "waiting", text: String(localized: "בהמתנה"), icon: "hourglass", tint: Theme.Colors.lilac))
            }
        }
        if item.isReference {
            result.append(Tag(id: "reference", text: String(localized: "לעיון"), icon: "book", tint: Theme.Colors.surface))
        }
        if item.isArchived {
            result.append(Tag(id: "archived", text: String(localized: "בארכיון"), icon: "archivebox", tint: Theme.Colors.surface))
        }
        if model.store.isPinnedToday(item) {
            result.append(Tag(id: "pinned", text: String(localized: "נעוץ להיום"), icon: "pin", tint: Theme.Colors.peach))
        }
        if let due = item.dueDate {
            let day = due.formatted(date: .abbreviated, time: .omitted)
            result.append(Tag(id: "due", text: String(localized: "מועד: \(day)"), icon: "calendar", tint: Theme.Colors.surface))
        }
        if let reminder = item.reminderAt, reminder > Date.now {
            let when = reminder.formatted(date: .abbreviated, time: .shortened)
            result.append(Tag(id: "reminder", text: String(localized: "תזכורת: \(when)"), icon: "bell", tint: Theme.Colors.surface))
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if isEditing {
                TextField("כותרת", text: $draft, axis: .vertical)
                    .font(Theme.Fonts.hero)
                    .lineLimit(1...4)
                    .focused($focused)
                    .submitLabel(.done)
                    .regaField()
                    .accessibilityIdentifier("detail.title.field")
                    .onAppear { focused = true }
                    .onChange(of: draft) { _, value in
                        // Return ends editing; a title is one line of meaning.
                        if value.contains("\n") {
                            draft = value.replacingOccurrences(of: "\n", with: " ")
                            commit()
                        }
                    }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.Space.s) { editButtons }
                    VStack(alignment: .leading, spacing: Theme.Space.s) { editButtons }
                }
            } else {
                HStack(alignment: .top, spacing: Theme.Space.s) {
                    Text(item.title)
                        .font(Theme.Fonts.hero)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("detail.title")
                    Button {
                        draft = item.title
                        isEditing = true
                    } label: {
                        Image(systemName: "pencil")
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("עריכת הכותרת"))
                }
            }
            if !tags.isEmpty {
                ItemFlowLayout(spacing: Theme.Space.s) {
                    ForEach(tags) { tag in
                        Label(tag.text, systemImage: tag.icon)
                            .font(Theme.Fonts.caption.weight(.medium))
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .padding(.horizontal, Theme.Space.m)
                            .padding(.vertical, Theme.Space.xs + 2)
                            .background(tag.tint, in: Capsule(style: .continuous))
                            .overlay(Capsule(style: .continuous).strokeBorder(Theme.Colors.border.opacity(0.6), lineWidth: 1))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var editButtons: some View {
        Button("שמירת הכותרת") { commit() }
            .buttonStyle(QuietButtonStyle())
            .disabled(draft.trimmed.isEmpty)
        Button("ביטול") { isEditing = false }
            .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
    }

    /// The field closes only after the title was really saved; on failure what was typed stays.
    private func commit() {
        let title = draft.trimmed
        guard !title.isEmpty else { return }
        guard title != item.title else {
            isEditing = false
            return
        }
        do {
            try model.store.rename(item, to: title)
            isEditing = false
            Task { await model.store.refreshReminderText(item) }
        } catch {
            model.say(String(localized: "לא הצלחנו לשמור. מה שכתבת עדיין כאן — אפשר לנסות שוב."), isError: true)
        }
    }
}

// MARK: 2. Where I stopped / what I decided

struct ItemMarkerSection: View {
    let item: Item
    let onLeaveNote: () -> Void
    @Environment(AppModel.self) private var model
    @State private var showHistory = false
    @State private var isEditingHistory = false
    @State private var noteToDelete: ProgressNote?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let notes = item.sortedNotes
        // The decision stays in view even after later "where I stopped" lines were added.
        let decision = item.latestDecision
        let stop = item.latestStop
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if let decision {
                markerCard(decision, title: "מה החלטתי", systemImage: "checkmark.seal", isIdentified: true)
            }
            if let stop {
                markerCard(stop, title: "איפה עצרתי", systemImage: "bookmark", isIdentified: decision == nil)
            }
            if decision == nil && stop == nil {
                SectionLabel(title: "איפה עצרתי", systemImage: "bookmark")
            }

            if item.status != .done {
                Button("לכתוב איפה עצרתי", action: onLeaveNote)
                    .buttonStyle(QuietButtonStyle(tint: decision == nil && stop == nil ? Theme.Colors.lilac : Theme.Colors.surface))
                    .accessibilityIdentifier("detail.stopNote")
            }

            if !notes.isEmpty {
                history(notes)
            }
        }
        .confirmationDialog("למחוק את השורה הזאת?", isPresented: Binding(
            get: { noteToDelete != nil },
            set: { if !$0 { noteToDelete = nil } }
        ), titleVisibility: .visible) {
            Button("מחיקה", role: .destructive) {
                if let note = noteToDelete {
                    model.attempt { try model.store.deleteNote(note) }
                }
                noteToDelete = nil
            }
            Button("ביטול", role: .cancel) { noteToDelete = nil }
        }
    }

    @ViewBuilder
    private func markerCard(_ note: ProgressNote, title: LocalizedStringKey, systemImage: String,
                            isIdentified: Bool) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel(title: title, systemImage: systemImage)
            Text(note.text)
                .font(Theme.Fonts.body)
                .foregroundStyle(Theme.Colors.textPrimary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier(isIdentified ? "detail.marker" : "detail.marker.stop")
            Text(note.createdAt, format: .relative(presentation: .named))
                .font(Theme.Fonts.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
        .regaCard(tint: Theme.Colors.lilac)
    }

    /// Same chevron toggle as the context on "עכשיו", instead of the stock disclosure control.
    @ViewBuilder
    private func history(_ notes: [ProgressNote]) -> some View {
        Button {
            withAnimation(Theme.motion(reduce: reduceMotion)) { showHistory.toggle() }
        } label: {
            Label("כל ההיסטוריה", systemImage: showHistory ? "chevron.up" : "chevron.down")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(TextButtonStyle())
        .accessibilityValue(showHistory ? Text("פתוח") : Text("סגור"))
        if showHistory {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                ForEach(notes) { note in
                    HStack(alignment: .top, spacing: Theme.Space.s) {
                        VStack(alignment: .leading, spacing: 2) {
                            noteText(note)
                                .font(Theme.Fonts.body)
                                .foregroundStyle(Theme.Colors.textPrimary)
                            Text(note.createdAt, format: .dateTime.day().month().hour().minute())
                                .font(Theme.Fonts.caption)
                                .foregroundStyle(Theme.Colors.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        if isEditingHistory {
                            Button { noteToDelete = note } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(Theme.Colors.danger)
                                    .frame(minWidth: 44, minHeight: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text("מחיקת השורה"))
                        }
                    }
                    .contentShape(Rectangle())
                    .contextMenu {
                        Button("מחיקה", systemImage: "trash", role: .destructive) { noteToDelete = note }
                    }
                }
                Button(isEditingHistory ? "סיום עריכה" : "עריכת ההיסטוריה") { isEditingHistory.toggle() }
                    .buttonStyle(TextButtonStyle())
            }
        }
    }

    private func noteText(_ note: ProgressNote) -> Text {
        switch note.kind {
        case .stepDone: return Text("בוצע: \(note.text)")
        case .decision: return Text("החלטתי: \(note.text)")
        case .stoppedAt: return Text("עצרתי: \(note.text)")
        case .note: return Text(note.text)
        }
    }
}
