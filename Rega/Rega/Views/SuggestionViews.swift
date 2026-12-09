import SwiftUI

/// An AI suggestion for an item, kept visibly apart from the user's own source.
/// Nothing is applied until the user taps "לאמץ" on a specific line, and every line can be edited first.
struct SuggestionSheet: View {
    let item: Item
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private enum Phase {
        case loading
        case loaded(AIProvider)
        case empty
        case error(AIError)
        case nothingToSend
    }

    @State private var phase: Phase = .loading
    @State private var title = ""
    @State private var nextStep = ""
    @State private var breakdown: [BreakdownLine] = []
    @State private var titleAdopted = false
    @State private var adoptedStep: String?
    @State private var saveFailed = false
    @State private var request: Task<Void, Never>?

    private struct BreakdownLine: Identifiable {
        let id = UUID()
        var text: String
    }

    var body: some View {
        ItemSheetScaffold(title: "הצעה לצעד הבא", closeTitle: "סגירה", largeOnly: false) {
            switch phase {
            case .loading:
                loadingBody
            case .loaded(let provider):
                loadedBody(provider)
            case .empty:
                message("לא נמצאה הצעה מתאימה. אפשר להגדיר צעד ידנית.", canRetry: true)
            case .nothingToSend:
                message("אין בפריט טקסט שאפשר להציע לפיו. אפשר להגדיר צעד ידנית.", canRetry: false)
            case .error(let error):
                errorBody(error)
            }
        }
        .onAppear { if request == nil { start() } }
        .onDisappear { request?.cancel() }
    }

    // MARK: States

    private var loadingBody: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(spacing: Theme.Space.s) {
                ProgressView()
                Text("מכין הצעה…")
                    .font(Theme.Fonts.body)
                    .foregroundStyle(Theme.Colors.textPrimary)
            }
            if AIService.shared.provider(for: item.combinedSourceText) == .external {
                Text("הטקסט של הפריט נשלח לשירות החיצוני שהגדרת בהגדרות.")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            Button("ביטול") {
                request?.cancel()
                dismiss()
            }
            .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
        }
    }

    private func loadedBody(_ provider: AIProvider) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                SectionLabel(title: provider == .onDevice ? "הצעה (נוצרה על ידי AI במכשיר)"
                                                           : "הצעה (נוצרה על ידי AI בשירות חיצוני)",
                             systemImage: "sparkles")
                Text("זו הצעה בלבד. המקור שלך נשאר כמו שהוא, ושום דבר לא משתנה עד שבוחרים להשתמש בהצעה.")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }

            if !nextStep.trimmed.isEmpty || adoptedStep != nil {
                suggestionCard(label: "צעד הבא מוצע") {
                    TextField("צעד הבא", text: $nextStep, axis: .vertical)
                        .lineLimit(1...4)
                        .regaField()
                    adoptStepButton(for: nextStep)
                }
            }

            if !breakdown.isEmpty {
                suggestionCard(label: "פירוק לצעדים קטנים") {
                    Text("הפריט מחזיק צעד אחד בכל פעם. אפשר לבחור אחד מהם כצעד הבא.")
                        .font(Theme.Fonts.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                    ForEach($breakdown) { $line in
                        VStack(alignment: .leading, spacing: Theme.Space.s) {
                            TextField("צעד", text: $line.text, axis: .vertical)
                                .lineLimit(1...4)
                                .regaField()
                            adoptStepButton(for: line.text)
                        }
                    }
                }
            }

            if !title.trimmed.isEmpty {
                suggestionCard(label: "כותרת מוצעת") {
                    TextField("כותרת", text: $title, axis: .vertical)
                        .lineLimit(1...3)
                        .regaField()
                    if titleAdopted {
                        adoptedLabel("הכותרת עודכנה")
                    } else {
                        Button("להשתמש בזה ככותרת") { adoptTitle() }
                            .buttonStyle(QuietButtonStyle())
                            .disabled(title.trimmed.isEmpty)
                    }
                }
            }

            ItemInlineError(isVisible: saveFailed, message: "לא הצלחנו לשמור את השינוי. אפשר לנסות שוב.")
        }
    }

    private func suggestionCard<Inner: View>(label: LocalizedStringKey, @ViewBuilder content: () -> Inner) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionLabel(title: label)
            content()
        }
        .regaCard(tint: Theme.Colors.peach, padding: Theme.Space.m)
    }

    @ViewBuilder
    private func adoptStepButton(for text: String) -> some View {
        if let adoptedStep, adoptedStep == text.trimmed {
            adoptedLabel("נקבע כצעד הבא")
        } else {
            Button("להשתמש בזה כצעד הבא") { adoptStep(text) }
                .buttonStyle(QuietButtonStyle())
                .disabled(text.trimmed.isEmpty)
        }
    }

    private func adoptedLabel(_ title: LocalizedStringKey) -> some View {
        Label(title, systemImage: "checkmark")
            .font(Theme.Fonts.label)
            .foregroundStyle(Theme.Colors.textPrimary)
            .frame(minHeight: 44)
    }

    private func message(_ text: LocalizedStringKey, canRetry: Bool) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Text(text)
                .font(Theme.Fonts.body)
                .foregroundStyle(Theme.Colors.textPrimary)
            if canRetry {
                Button("לנסות שוב") { start() }
                    .buttonStyle(QuietButtonStyle())
            }
        }
    }

    @ViewBuilder
    private func errorBody(_ error: AIError) -> some View {
        switch error {
        case .offline:
            message("אין חיבור כרגע. אפשר להגדיר צעד ידנית.", canRetry: true)
        case .noProvider:
            message("הצעות AI לא זמינות כרגע. אפשר להפעיל אותן בהגדרות, או להגדיר צעד ידנית.", canRetry: false)
        case .invalidKey:
            message("המפתח של השירות החיצוני לא התקבל. אפשר לעדכן אותו בהגדרות.", canRetry: false)
        case .failed:
            message("לא הצלחנו לקבל הצעה. אפשר לנסות שוב או להגדיר צעד ידנית.", canRetry: true)
        }
    }

    // MARK: Actions

    private func start() {
        request?.cancel()
        let text = item.combinedSourceText.trimmed
        guard !text.isEmpty else {
            phase = .nothingToSend
            return
        }
        // The service enforces consent for the external provider as well; this is the first gate.
        guard AIService.shared.provider(for: text) != nil else {
            phase = .error(.noProvider)
            return
        }
        phase = .loading
        request = Task {
            do {
                let result = try await AIService.shared.suggest(for: text)
                if Task.isCancelled { return }
                let suggestion = result.suggestion
                title = (suggestion.title ?? "").trimmed
                nextStep = (suggestion.nextStep ?? "").trimmed
                breakdown = suggestion.breakdown.map(\.trimmed).filter { !$0.isEmpty }.map { BreakdownLine(text: $0) }
                titleAdopted = false
                adoptedStep = nil
                if title.isEmpty, nextStep.isEmpty, breakdown.isEmpty {
                    phase = .empty
                } else {
                    phase = .loaded(result.provider)
                }
            } catch {
                if Task.isCancelled { return }
                phase = .error((error as? AIError) ?? .failed)
            }
        }
    }

    private func adoptStep(_ text: String) {
        let step = text.trimmed
        guard !step.isEmpty else { return }
        do {
            // Duration stays unset: it is never guessed.
            try model.store.setNextStep(item, text: step, minutes: nil)
            saveFailed = false
            adoptedStep = step
            model.hapticSuccess()
            Task { await model.store.refreshReminderText(item) }
        } catch {
            saveFailed = true
        }
    }

    private func adoptTitle() {
        let newTitle = title.trimmed
        guard !newTitle.isEmpty else { return }
        do {
            try model.store.rename(item, to: newTitle)
            saveFailed = false
            titleAdopted = true
            model.hapticSuccess()
            Task { await model.store.refreshReminderText(item) }
        } catch {
            saveFailed = true
        }
    }
}
