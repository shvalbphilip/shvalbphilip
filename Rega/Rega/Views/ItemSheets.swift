import SwiftUI

/// Shared frame for the small sheets opened from an item.
///
/// The main action goes in `bottomBar`, which stays pinned above the keyboard. While `hasUnsavedInput`
/// is true the sheet cannot be swiped away by accident; the visible close button still works.
struct ItemSheetScaffold<Content: View, Bar: View>: View {
    let title: LocalizedStringKey
    let closeTitle: LocalizedStringKey?
    let hasUnsavedInput: Bool
    let largeOnly: Bool
    let content: Content
    let bottomBar: Bar
    @Environment(\.dismiss) private var dismiss

    init(title: LocalizedStringKey, closeTitle: LocalizedStringKey? = "סגירה",
         hasUnsavedInput: Bool = false, largeOnly: Bool = true,
         @ViewBuilder content: () -> Content, @ViewBuilder bottomBar: () -> Bar) {
        self.title = title
        self.closeTitle = closeTitle
        self.hasUnsavedInput = hasUnsavedInput
        self.largeOnly = largeOnly
        self.content = content()
        self.bottomBar = bottomBar()
    }

    private var detents: Set<PresentationDetent> { largeOnly ? [.large] : [.medium, .large] }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    content
                }
                .padding(Theme.Space.l)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if Bar.self != EmptyView.self {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        bottomBar
                    }
                    .padding(.horizontal, Theme.Space.l)
                    .padding(.vertical, Theme.Space.s)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.Colors.bg)
                    .overlay(alignment: .top) { Theme.Colors.border.opacity(0.6).frame(height: 1) }
                }
            }
            .regaScreen()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let closeTitle {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(closeTitle) { dismiss() }
                    }
                }
            }
        }
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(hasUnsavedInput)
    }
}

extension ItemSheetScaffold where Bar == EmptyView {
    init(title: LocalizedStringKey, closeTitle: LocalizedStringKey? = "סגירה",
         hasUnsavedInput: Bool = false, largeOnly: Bool = true,
         @ViewBuilder content: () -> Content) {
        self.init(title: title, closeTitle: closeTitle, hasUnsavedInput: hasUnsavedInput,
                  largeOnly: largeOnly, content: content, bottomBar: { EmptyView() })
    }
}

/// Inline, calm failure line. The content the user typed stays where it is.
struct ItemInlineError: View {
    let isVisible: Bool
    var message: LocalizedStringKey = "לא הצלחנו לשמור. מה שכתבת עדיין כאן — אפשר לנסות שוב."

    var body: some View {
        if isVisible {
            Text(message)
                .font(Theme.Fonts.caption)
                .foregroundStyle(Theme.Colors.danger)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: After a step

/// Shown right after a step was marked done. Three clear choices, or "later".
struct AfterStepSheet: View {
    let item: Item
    /// Undo of the step that was just completed (the toast sits behind this sheet).
    var undo: UndoableAction?
    let onFinished: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var newStep = ""
    @State private var minutes: Int?
    @State private var note = ""
    @State private var stepSaved = false
    @State private var noteSaved = false
    @State private var failed = false

    var body: some View {
        ItemSheetScaffold(title: "יפה. מה עכשיו?", closeTitle: "אחר כך", hasUnsavedInput: hasUnsavedInput) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionLabel(title: "צעד חדש", systemImage: "arrow.forward.circle")
                if stepSaved {
                    savedLine("הצעד הבא נשמר")
                } else {
                    TextField("מה הצעד הקטן הבא?", text: $newStep, axis: .vertical)
                        .lineLimit(1...4)
                        .regaField()
                        .accessibilityIdentifier("after.newStep")
                    Text("כמה זמן זה בערך? רק אם ידוע לך.")
                        .font(Theme.Fonts.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                    CaptureDurationChips(minutes: $minutes, identifier: "after.minutes")
                    Button("שמירת הצעד") { saveStep() }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(newStep.trimmed.isEmpty)
                        .accessibilityIdentifier("after.saveStep")
                }
            }
            .regaCard(tint: Theme.Colors.sage)

            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionLabel(title: "להשאיר משפט לפעם הבאה", systemImage: "bookmark")
                if noteSaved {
                    savedLine("המשפט נשמר")
                } else {
                    TextField("איפה עצרת? מה חשוב לזכור?", text: $note, axis: .vertical)
                        .lineLimit(1...4)
                        .regaField()
                        .accessibilityIdentifier("after.note")
                    Button("שמירת המשפט") { saveNote() }
                        .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
                        .disabled(note.trimmed.isEmpty)
                        .accessibilityIdentifier("after.saveNote")
                }
            }
            .regaCard(tint: Theme.Colors.lilac)

            ItemInlineError(isVisible: failed)

            Button("לסיים את הפריט") { finish() }
                .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("after.finish")

            if let undo, !stepSaved {
                Button("לא סיימתי, לבטל את הסימון") {
                    undo.undo()
                    model.toast = nil
                    dismiss()
                }
                .buttonStyle(TextButtonStyle(foreground: Theme.Colors.textSecondary))
            }
        }
    }

    private var hasUnsavedInput: Bool {
        (!stepSaved && !newStep.trimmed.isEmpty) || (!noteSaved && !note.trimmed.isEmpty)
    }

    private func savedLine(_ text: LocalizedStringKey) -> some View {
        Label(text, systemImage: "checkmark")
            .font(Theme.Fonts.label)
            .foregroundStyle(Theme.Colors.textPrimary)
            .frame(minHeight: 44)
    }

    private func saveStep() {
        do {
            try model.store.setNextStep(item, text: newStep, minutes: minutes)
            failed = false
            stepSaved = true
            // The "step done" toast behind this sheet offers an undo that no longer applies.
            model.toast = nil
            model.hapticSuccess()
            Task { await model.store.refreshReminderText(item) }
            // Close unless there is still an unsaved sentence in the other field.
            if note.trimmed.isEmpty || noteSaved {
                model.say(String(localized: "הצעד הבא נשמר"))
                dismiss()
            }
        } catch {
            failed = true
        }
    }

    private func saveNote() {
        do {
            try model.store.addNote(.stoppedAt, text: note, to: item)
            failed = false
            noteSaved = true
            model.hapticSuccess()
            if newStep.trimmed.isEmpty || stepSaved {
                model.say(String(localized: "נשמר לפעם הבאה"))
                dismiss()
            }
        } catch {
            failed = true
        }
    }

    private func finish() {
        do {
            let undoFinish = try model.store.finish(item)
            model.hapticSuccess()
            model.say(undoFinish)
            dismiss()
            onFinished()
        } catch {
            failed = true
        }
    }
}

// MARK: Stop note

struct StopNoteSheet: View {
    let item: Item
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var isDecision = false
    @State private var failed = false
    @FocusState private var focused: Bool

    var body: some View {
        ItemSheetScaffold(title: isDecision ? "מה החלטתי" : "איפה עצרתי", closeTitle: "ביטול",
                          hasUnsavedInput: !text.trimmed.isEmpty) {
            Text("משפט קצר לעצמך לפעם הבאה")
                .font(Theme.Fonts.body)
                .foregroundStyle(Theme.Colors.textSecondary)
            ItemFlowLayout(spacing: Theme.Space.s) {
                ChipButton(title: "איפה עצרתי", isSelected: !isDecision) { isDecision = false }
                    .accessibilityIdentifier("stop.kind.stop")
                ChipButton(title: "מה החלטתי", isSelected: isDecision) { isDecision = true }
                    .accessibilityIdentifier("stop.kind.decision")
            }
            TextField(placeholder, text: $text, axis: .vertical)
                .lineLimit(2...6)
                .focused($focused)
                .regaField()
                .accessibilityIdentifier("stop.text")
        } bottomBar: {
            ItemInlineError(isVisible: failed)
            Button("שמירה") { save() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(text.trimmed.isEmpty)
                .accessibilityIdentifier("stop.save")
        }
        .onAppear { focused = true }
    }

    private var placeholder: LocalizedStringKey {
        isDecision ? "למשל: הולכים על האפשרות הפשוטה" : "למשל: נשאר לבדוק את המחיר"
    }

    private func save() {
        do {
            try model.store.addNote(isDecision ? .decision : .stoppedAt, text: text, to: item)
            model.hapticSuccess()
            model.say(isDecision ? String(localized: "ההחלטה נשמרה") : String(localized: "נשמר לפעם הבאה"))
            dismiss()
        } catch {
            failed = true
        }
    }
}

// MARK: Step editor

struct StepEditorSheet: View {
    let item: Item
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @State private var minutes: Int?
    @State private var failed = false
    @FocusState private var focused: Bool

    init(item: Item) {
        self.item = item
        _text = State(initialValue: item.nextStep)
        _minutes = State(initialValue: item.nextStepMinutes)
    }

    var body: some View {
        ItemSheetScaffold(title: "הצעד הבא", closeTitle: "ביטול",
                          hasUnsavedInput: text.trimmed != item.nextStep.trimmed) {
            TextField("מה הצעד הקטן הבא?", text: $text, axis: .vertical)
                .lineLimit(1...5)
                .focused($focused)
                .regaField()
                .accessibilityIdentifier("step.text")
            Text("כמה זמן זה בערך? רק אם ידוע לך.")
                .font(Theme.Fonts.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
            CaptureDurationChips(minutes: $minutes, identifier: "step.minutes")
            if item.hasNextStep {
                Button("הסרת הצעד") { save("") }
                    .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface, foreground: Theme.Colors.danger))
                    .accessibilityIdentifier("step.remove")
            }
        } bottomBar: {
            ItemInlineError(isVisible: failed)
            Button("שמירת הצעד") { save(text) }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(text.trimmed.isEmpty)
                .accessibilityIdentifier("step.save")
        }
        .onAppear { focused = true }
    }

    private func save(_ value: String) {
        do {
            try model.store.setNextStep(item, text: value, minutes: value.trimmed.isEmpty ? nil : minutes)
            model.hapticSuccess()
            model.say(value.trimmed.isEmpty ? String(localized: "הצעד הוסר") : String(localized: "הצעד הבא נשמר"))
            Task { await model.store.refreshReminderText(item) }
            dismiss()
        } catch {
            failed = true
        }
    }
}
