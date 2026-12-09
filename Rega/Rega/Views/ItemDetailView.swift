import SwiftUI
import SwiftData

/// The one place to come back to: what this is, where I stopped, the one next step, the source.
struct ItemDetailView: View {
    let itemID: UUID
    @Query private var items: [Item]

    init(itemID: UUID) {
        self.itemID = itemID
        let id = itemID
        _items = Query(filter: #Predicate<Item> { $0.id == id })
    }

    var body: some View {
        if let item = items.first {
            ItemDetailContent(item: item)
        } else {
            ItemMissingView()
        }
    }
}

private struct ItemMissingView: View {
    var body: some View {
        VStack(spacing: Theme.Space.m) {
            Image(systemName: "tray")
                .font(.largeTitle)
                .foregroundStyle(Theme.Colors.textSecondary)
                .accessibilityHidden(true)
            Text("הפריט הזה כבר לא קיים")
                .font(Theme.Fonts.cardTitle)
                .foregroundStyle(Theme.Colors.textPrimary)
                .multilineTextAlignment(.center)
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .regaScreen()
    }
}

enum ItemSheet: Identifiable {
    case afterStep, stopNote, stepEditor, reminder(Date?), waiting, dueDate, addSource, suggestion

    var id: String {
        switch self {
        case .afterStep: return "afterStep"
        case .stopNote: return "stopNote"
        case .stepEditor: return "stepEditor"
        case .reminder: return "reminder"
        case .waiting: return "waiting"
        case .dueDate: return "dueDate"
        case .addSource: return "addSource"
        case .suggestion: return "suggestion"
        }
    }
}

extension Item {
    /// Everything textual the user saved in this item, in order. Used for rule-based hints and, on request, AI suggestions.
    var combinedSourceText: String {
        var parts: [String] = []
        for source in sortedSources {
            if !source.text.trimmed.isEmpty {
                parts.append(source.text)
            } else if let link = source.urlString, !link.isEmpty {
                parts.append(link)
            }
            if let recognized = source.ocrText, !recognized.trimmed.isEmpty { parts.append(recognized) }
            if let transcript = source.transcript, !transcript.trimmed.isEmpty { parts.append(transcript) }
        }
        return parts.joined(separator: "\n")
    }
}

struct ItemDetailContent: View {
    let item: Item
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var sheet: ItemSheet?
    @State private var player = AudioPlayer()
    @State private var confirmDelete = false
    /// Set just before a permanent delete so the screen stops reading the item.
    @State private var isGone = false
    @State private var foundDate: Date?
    /// Dismissed date hints ("<item id>|<date>"), kept across visits so "לא עכשיו" is not asked again.
    @AppStorage("dismissedDateHints") private var dismissedDateHints = ""
    @State private var lastStepUndo: UndoableAction?

    var body: some View {
        if isGone {
            Color.clear.regaScreen()
        } else {
            content
        }
    }

    private var content: some View {
        let sourceText = item.combinedSourceText
        return ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                ItemHeaderSection(item: item)
                if let date = dateSuggestion {
                    dateHint(date)
                }
                ItemMarkerSection(item: item) { sheet = .stopNote }
                ItemNextStepSection(
                    item: item,
                    onComplete: completeStep,
                    onEdit: { sheet = .stepEditor },
                    onSuggest: { sheet = .suggestion },
                    onFinish: finish,
                    onReopen: { model.attempt { try model.store.reopen(item) } },
                    onMakeActionable: { model.attempt { try model.store.setReference(item, false) } }
                )
                ItemSourcesSection(item: item) { sheet = .addSource }
            }
            .padding(Theme.Space.l)
        }
        .scrollDismissesKeyboard(.interactively)
        .regaScreen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { moreMenu }
        }
        .sheet(item: $sheet) { which in
            sheetContent(which)
        }
        .confirmationDialog("למחוק לצמיתות? אי אפשר לבטל מחיקה.", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("מחיקה", role: .destructive) { deleteItem() }
            Button("ביטול", role: .cancel) {}
        }
        .environment(player)
        .onDisappear { player.stop() }
        .task {
            // After the push has settled, so the sheet is not presented mid-transition.
            guard model.pendingAfterStepID == item.id else { return }
            try? await Task.sleep(for: .milliseconds(450))
            showPendingAfterStep()
        }
        .task(id: sourceText) {
            foundDate = TextHintParser.parse(sourceText).dates.first
        }
    }

    @ViewBuilder
    private func sheetContent(_ which: ItemSheet) -> some View {
        switch which {
        case .afterStep:
            AfterStepSheet(item: item, undo: lastStepUndo) { dismiss() }
        case .stopNote:
            StopNoteSheet(item: item)
        case .stepEditor:
            StepEditorSheet(item: item)
        case .reminder(let prefill):
            ReminderSheet(item: item, prefill: prefill)
        case .waiting:
            WaitingSheet(item: item)
        case .dueDate:
            DueDateSheet(item: item)
        case .addSource:
            AddSourceSheet(item: item)
        case .suggestion:
            SuggestionSheet(item: item)
        }
    }

    // MARK: Date found by rules

    private var dateSuggestion: Date? {
        guard let foundDate, !isDateHintDismissed(foundDate), item.reminderAt == nil, item.status != .done,
              !item.isArchived, foundDate > Date.now else { return nil }
        return foundDate
    }

    private func dateHintKey(_ date: Date) -> String {
        "\(item.id.uuidString)|\(Int(date.timeIntervalSince1970))"
    }

    private func isDateHintDismissed(_ date: Date) -> Bool {
        dismissedDateHints.split(separator: ",").map(String.init).contains(dateHintKey(date))
    }

    private func dismissDateHint(_ date: Date) {
        // A short rolling list is enough; old entries fall off.
        var keys = dismissedDateHints.split(separator: ",").map(String.init)
        keys.append(dateHintKey(date))
        dismissedDateHints = keys.suffix(200).joined(separator: ",")
    }

    /// Only the day is shown: the text may not have named an hour, and none is made up here.
    private func dateHint(_ date: Date) -> some View {
        let formatted = date.formatted(date: .abbreviated, time: .omitted)
        return CaptureHintChip(text: Text("הצעה: בטקסט מופיע התאריך \(formatted). לקבוע תזכורת?"),
                               acceptTitle: "לבחור זמן לתזכורת") {
            sheet = .reminder(date)
        } onDismiss: {
            dismissDateHint(date)
        }
    }

    // MARK: Menu

    private var moreMenu: some View {
        let pinned = model.store.isPinnedToday(item)
        return Menu {
            // A finished or archived item is not pinned to today and gets no new reminder.
            if item.status != .done && !item.isArchived {
                Button(pinned ? "הסרת נעיצה" : "נעיצה להיום", systemImage: pinned ? "pin.slash" : "pin") {
                    model.attempt { try model.store.setPinnedToday(item, !pinned) }
                }
                Button("תזכורת…", systemImage: "bell") { sheet = .reminder(nil) }
                    .accessibilityIdentifier("detail.reminder")
            }
            if item.isArchived {
                EmptyView()
            } else if item.status == .waiting {
                Button("החזרה לפעילים", systemImage: "arrow.uturn.backward") {
                    model.attempt { try model.store.clearWaiting(item) }
                }
            } else if item.status == .active {
                Button("בהמתנה…", systemImage: "hourglass") { sheet = .waiting }
            }
            Button("מועד…", systemImage: "calendar") { sheet = .dueDate }
            Button(item.isReference ? "לא רק לעיון" : "לעיון בלבד", systemImage: "book") {
                model.attempt { try model.store.setReference(item, !item.isReference) }
            }
            Divider()
            if item.status == .done {
                Button("פתיחה מחדש", systemImage: "arrow.counterclockwise") {
                    model.attempt { try model.store.reopen(item) }
                }
            } else {
                Button("לסיים את הפריט", systemImage: "checkmark.circle") { finish() }
            }
            if item.isArchived {
                Button("הוצאה מהארכיון", systemImage: "tray.and.arrow.up") {
                    model.attempt { try model.store.unarchive(item) }
                }
            } else {
                Button("ארכיון", systemImage: "archivebox") { archive() }
            }
            if !item.combinedSourceText.trimmed.isEmpty {
                ShareLink(item: item.combinedSourceText) { Label("שיתוף", systemImage: "square.and.arrow.up") }
            }
            Divider()
            Button("מחיקה", systemImage: "trash", role: .destructive) { confirmDelete = true }
        } label: {
            Label("עוד", systemImage: "ellipsis.circle")
        }
        .accessibilityIdentifier("detail.more")
    }

    // MARK: Actions

    /// A step completed from "עכשיו" lands here: offer the same "what now?" as completing it on this screen.
    private func showPendingAfterStep() {
        guard model.pendingAfterStepID == item.id else { return }
        lastStepUndo = model.pendingAfterStepUndo
        model.pendingAfterStepID = nil
        model.pendingAfterStepUndo = nil
        sheet = .afterStep
    }

    private func completeStep() {
        do {
            let undo = try model.store.completeStep(item)
            guard let undo else { return }
            lastStepUndo = undo
            model.hapticSuccess()
            model.say(undo)
            sheet = .afterStep
        } catch {
            model.say(String(localized: "לא הצלחנו לשמור את השינוי. אפשר לנסות שוב."), isError: true)
        }
    }

    private func finish() {
        do {
            let undo = try model.store.finish(item)
            model.hapticSuccess()
            model.say(undo)
            dismiss()
        } catch {
            model.say(String(localized: "לא הצלחנו לשמור את השינוי. אפשר לנסות שוב."), isError: true)
        }
    }

    private func archive() {
        do {
            let undo = try model.store.archive(item)
            model.say(undo)
            dismiss()
        } catch {
            model.say(String(localized: "לא הצלחנו לשמור את השינוי. אפשר לנסות שוב."), isError: true)
        }
    }

    private func deleteItem() {
        player.stop()
        isGone = true
        do {
            try model.store.delete(item)
            model.say(String(localized: "הפריט נמחק"))
            dismiss()
        } catch {
            isGone = false
            model.say(String(localized: "לא הצלחנו למחוק. אפשר לנסות שוב."), isError: true)
        }
    }
}
