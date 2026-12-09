import SwiftUI
import PhotosUI

/// Fast capture: write or attach, one tap to save. Everything else is optional.
struct CaptureSheet: View {
    private enum Field: Hashable { case text, step }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var draft = CaptureDraft()
    @State private var nextStep = ""
    @State private var minutes: Int?
    @State private var isReference = false
    @State private var showStep = false
    @State private var hints = TextHintParser.parse("")
    @State private var stepHintDismissed = false
    @State private var decisionHintDismissed = false
    @State private var acceptedDecision: String?
    @State private var saveFailed = false
    @State private var confirmDiscard = false
    @State private var didSave = false
    @FocusState private var focus: Field?

    private var stepHint: String? {
        guard !isReference, !stepHintDismissed, nextStep.trimmed.isEmpty,
              let hint = hints.nextStep?.trimmed, !hint.isEmpty else { return nil }
        return hint
    }

    private var decisionHint: String? {
        guard !decisionHintDismissed, acceptedDecision == nil,
              let hint = hints.decision?.trimmed, !hint.isEmpty else { return nil }
        return hint
    }

    var body: some View {
        @Bindable var bound = draft
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    TextField("מחשבה, קישור, משהו להמשיך…", text: $bound.text, axis: .vertical)
                        .lineLimit(3...)
                        .font(Theme.Fonts.body)
                        .focused($focus, equals: .text)
                        .regaField()
                        .accessibilityIdentifier("capture.text")

                    suggestions
                    CapturePhotoStrip(draft: draft)
                    stepSection
                    referenceToggle
                }
                .padding(Theme.Space.l)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
            .regaScreen()
            .navigationTitle("מה לשמור?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("ביטול") {
                        if draft.hasContent { confirmDiscard = true } else { close() }
                    }
                    .accessibilityIdentifier("capture.cancel")
                }
            }
            .confirmationDialog("לסגור בלי לשמור?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("לסגור בלי לשמור", role: .destructive) { close() }
                Button("להמשיך לכתוב", role: .cancel) {}
            } message: {
                Text("מה שכתבת או צירפת כאן לא יישמר.")
            }
        }
        .interactiveDismissDisabled(draft.hasContent)
        .onAppear { focus = .text }
        .onChange(of: draft.hasContent) { _, hasContent in model.hasOpenDraft = hasContent }
        .onDisappear {
            if !didSave { draft.discard() }
            model.hasOpenDraft = false
            model.routePendingOpen()
        }
        .task(id: draft.text) {
            // Plain rules, checked a moment after typing stops.
            try? await Task.sleep(for: .milliseconds(350))
            if Task.isCancelled { return }
            hints = TextHintParser.parse(draft.text)
        }
    }

    // MARK: Parts

    @ViewBuilder
    private var suggestions: some View {
        if let hint = stepHint {
            CaptureHintChip(text: Text("הצעה: להגדיר כצעד הבא — ״\(hint)״"), acceptTitle: "להגדיר כצעד הבא") {
                nextStep = hint
                showStep = true
            } onDismiss: {
                stepHintDismissed = true
            }
        }
        if let hint = decisionHint {
            CaptureHintChip(text: Text("הצעה: לשמור כהחלטה — ״\(hint)״"), acceptTitle: "לשמור כהחלטה") {
                acceptedDecision = hint
            } onDismiss: {
                decisionHintDismissed = true
            }
        }
        if acceptedDecision != nil {
            HStack(alignment: .top, spacing: Theme.Space.s) {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    SectionLabel(title: "יישמר כהחלטה", systemImage: "checkmark.seal")
                    // Editable, like every accepted suggestion.
                    TextField("ההחלטה", text: decisionBinding, axis: .vertical)
                        .lineLimit(1...4)
                        .font(Theme.Fonts.body)
                        .regaField()
                        .accessibilityIdentifier("capture.decision")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    acceptedDecision = nil
                    decisionHintDismissed = true
                } label: {
                    Image(systemName: "xmark")
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("לא לשמור כהחלטה"))
            }
            .regaCard(tint: Theme.Colors.lilac, padding: Theme.Space.m)
        }
    }

    private var decisionBinding: Binding<String> {
        Binding(get: { acceptedDecision ?? "" }, set: { acceptedDecision = $0 })
    }

    /// A typed step stays visible in the row's title even when the field is folded away.
    private var stepToggleTitle: Text {
        let step = nextStep.trimmed
        if !showStep, !step.isEmpty { return Text("הצעד הבא: \(step)") }
        return Text("להוסיף צעד הבא (לא חובה)")
    }

    @ViewBuilder
    private var stepSection: some View {
        if !isReference {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Button {
                    withAnimation(Theme.motion(reduce: reduceMotion)) { showStep.toggle() }
                    if showStep { focus = .step }
                } label: {
                    HStack(spacing: Theme.Space.s) {
                        Image(systemName: showStep ? "chevron.down" : "plus.circle")
                            .foregroundStyle(Theme.Colors.action)
                            .accessibilityHidden(true)
                        stepToggleTitle
                            .font(Theme.Fonts.label)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("capture.addStep")
                .accessibilityValue(showStep ? Text("פתוח") : Text("סגור"))

                if showStep {
                    TextField("מה הצעד הקטן הבא?", text: $nextStep, axis: .vertical)
                        .lineLimit(1...4)
                        .focused($focus, equals: .step)
                        .regaField()
                        .accessibilityIdentifier("capture.nextStep")
                    Text("כמה זמן זה בערך? רק אם ידוע לך.")
                        .font(Theme.Fonts.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                    CaptureDurationChips(minutes: $minutes)
                }
            }
        }
    }

    private var referenceToggle: some View {
        Toggle(isOn: $isReference) {
            VStack(alignment: .leading, spacing: 2) {
                Text("לעיון בלבד")
                    .font(Theme.Fonts.label)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text("לא כל דבר צריך להפוך למשימה")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .tint(Theme.Colors.action)
        .frame(minHeight: 44)
        .accessibilityIdentifier("capture.reference")
    }

    private var bottomBar: some View {
        @Bindable var bound = draft
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            if saveFailed {
                Text("לא הצלחנו לשמור. הטקסט שלך עדיין כאן — אפשר לנסות שוב.")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !draft.hasContent, !nextStep.trimmed.isEmpty {
                // Says why saving is off, instead of a silent grey button.
                Text("כדי לשמור צריך טקסט, תמונה או הקלטה.")
                    .font(Theme.Fonts.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            RecordingControl(recorder: draft.recorder, player: draft.player, clip: $bound.clip)
            HStack(spacing: Theme.Space.m) {
                CapturePhotoButton(draft: draft)
                RecordingTrigger(recorder: draft.recorder, clip: $bound.clip)
                Button("שמירה") { save() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!draft.hasContent || draft.isLoadingPhotos)
                    .accessibilityIdentifier("capture.save")
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.s)
        .background(Theme.Colors.bg)
        .overlay(alignment: .top) { Theme.Colors.border.opacity(0.6).frame(height: 1) }
    }

    // MARK: Actions

    private func close() {
        draft.discard()
        dismiss()
    }

    private func save() {
        draft.finishRecordingIfNeeded()
        guard draft.hasContent else { return }
        let text = draft.text
        let parsed = TextHintParser.parse(text)

        // The original is always kept as the user gave it; suggestions never replace it.
        var sources: [NewSource] = []
        if !text.trimmed.isEmpty {
            if let url = parsed.firstURL {
                sources.append(.link(url, caption: text))
            } else {
                sources.append(.text(text))
            }
        }
        for photo in draft.photos {
            sources.append(.image(photo.data, fileExtension: "jpg", caption: ""))
        }
        let staged = draft.stagedAudio()
        if let staged {
            sources.append(.audio(fileURL: staged.url, duration: staged.duration, caption: ""))
        }

        let step = isReference ? "" : nextStep.trimmed
        do {
            let item = try model.store.create(title: title(for: text), sources: sources,
                                              nextStep: step, minutes: step.isEmpty ? nil : minutes,
                                              decision: acceptedDecision ?? "", isReference: isReference)
            didSave = true
            draft.audioWasSaved()
            SourceOCR.recognizeLater(item.sortedSources)
            model.hapticSuccess()
            model.say(String(localized: "נשמר"))
            dismiss()
        } catch {
            draft.audioSaveFailed(staged: staged)
            saveFailed = true
        }
    }

    private func title(for text: String) -> String {
        let fromText = TextHintParser.defaultTitle(for: text).trimmed
        if !fromText.isEmpty { return fromText }
        let stamp = Date.now.formatted(date: .abbreviated, time: .shortened)
        if !draft.photos.isEmpty { return String(localized: "תמונה \(stamp)") }
        return String(localized: "הקלטה \(stamp)")
    }
}

/// A rule-based suggestion found in the text. Labelled as a suggestion; applied only on tap.
struct CaptureHintChip: View {
    let text: Text
    let acceptTitle: LocalizedStringKey
    let onAccept: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            text
                .font(Theme.Fonts.body)
                .foregroundStyle(Theme.Colors.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Space.s) { buttons }
                VStack(alignment: .leading, spacing: Theme.Space.s) { buttons }
            }
        }
        .regaCard(tint: Theme.Colors.peach, padding: Theme.Space.m)
    }

    @ViewBuilder
    private var buttons: some View {
        Button(acceptTitle, action: onAccept)
            .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
        Button("לא עכשיו", action: onDismiss)
            .buttonStyle(TextButtonStyle(foreground: Theme.Colors.textSecondary))
    }
}
