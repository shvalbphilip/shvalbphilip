import Observation
import SwiftUI
import UIKit

/// State of the share sheet. Lives on the main actor; the file write happens off it.
@MainActor @Observable
final class ShareViewModel {
    enum Phase: Equatable { case editing, saving, saved }

    /// Created once per share sheet: a double tap or a retry rewrites the same capture.
    let captureID: String = UUID().uuidString
    let createdAt: Date = Date()

    private(set) var isLoading = true
    private(set) var content = SharedContent()
    private(set) var phase: Phase = .editing
    private(set) var errorMessage: String?
    var note: String = ""
    var nextStep: String = ""

    private let onDone: () -> Void
    private let onCancel: () -> Void

    init(onDone: @escaping () -> Void, onCancel: @escaping () -> Void) {
        self.onDone = onDone
        self.onCancel = onCancel
    }

    var canSave: Bool { !isLoading && phase == .editing }

    /// How long saving waits for the host app to hand over the content before it is allowed anyway.
    private static let loadTimeoutNanoseconds: UInt64 = 8_000_000_000

    func load(from items: [NSExtensionItem]) async {
        // A host that never answers must not leave "שמירה" disabled forever: a typed note can still be saved.
        let timeout = Task { [weak self] in
            try? await Task.sleep(nanoseconds: ShareViewModel.loadTimeoutNanoseconds)
            guard !Task.isCancelled else { return }
            self?.isLoading = false
        }
        let loaded = await ShareLoader.load(from: items)
        timeout.cancel()
        isLoading = false
        // Content that arrives after a save has started belongs to nothing any more.
        guard phase == .editing else { return }
        content = loaded
        // Do not overwrite something typed while the content was loading.
        if note.isEmpty { note = loaded.text }
    }

    func cancel() {
        guard phase != .saved else { return }
        onCancel()
    }

    func save() {
        guard canSave else { return }
        phase = .saving
        errorMessage = nil

        var attachments: [CapturePayload.Attachment] = []
        var files: [String: Data] = [:]
        for (index, image) in content.images.enumerated() {
            let name = "image-\(index + 1).jpg"
            attachments.append(CapturePayload.Attachment(kind: .image, fileName: name))
            files[name] = image.jpeg
        }
        let payload = CapturePayload(
            id: captureID,
            createdAt: createdAt,
            text: note.trimmingCharacters(in: .whitespacesAndNewlines),
            urlString: content.url?.absoluteString,
            nextStep: nextStep.trimmingCharacters(in: .whitespacesAndNewlines),
            attachments: attachments
        )

        Task {
            let failure: Error? = await Task.detached(priority: .userInitiated) { () -> Error? in
                do {
                    try CaptureInbox.shared().write(payload, files: files)
                    return nil
                } catch {
                    return error
                }
            }.value

            if let failure {
                errorMessage = Self.message(for: failure)
                phase = .editing
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                return
            }
            // Only now is it true.
            phase = .saved
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            // The confirmation is on screen for a moment only; with VoiceOver it is spoken and given time.
            let voiceOver = UIAccessibility.isVoiceOverRunning
            if voiceOver {
                UIAccessibility.post(notification: .announcement, argument: String(localized: "נשמר"))
            }
            try? await Task.sleep(nanoseconds: voiceOver ? 2_000_000_000 : 700_000_000)
            onDone()
        }
    }

    private static func message(for error: Error) -> String {
        if let inboxError = error as? CaptureInboxError {
            switch inboxError {
            case .noSharedContainer:
                return String(localized: "לא הצלחנו לשמור: אין גישה לאחסון המשותף של רגע.")
            case .nothingToSave:
                return String(localized: "אין כאן משהו לשמור.")
            }
        }
        return String(localized: "לא הצלחנו לשמור. אפשר לנסות שוב.")
    }
}

struct ShareView: View {
    @Bindable var model: ShareViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                Text("שמירה ברגע")
                    .font(Theme.Fonts.hero)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)

                preview

                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    SectionLabel(title: "הערה")
                    TextField("מה חשוב לזכור מזה? (לא חובה)", text: $model.note, axis: .vertical)
                        .lineLimit(2...8)
                        .font(Theme.Fonts.body)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .regaField()
                        .accessibilityIdentifier("share.note")
                }

                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    SectionLabel(title: "הצעד הבא")
                    TextField("צעד הבא (לא חובה)", text: $model.nextStep, axis: .vertical)
                        .lineLimit(1...3)
                        .font(Theme.Fonts.body)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .regaField()
                        .accessibilityIdentifier("share.nextStep")
                }

                if let message = model.errorMessage {
                    Label {
                        Text(message)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                    }
                    .font(Theme.Fonts.label)
                    .foregroundStyle(Theme.Colors.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("share.error")
                }
            }
            .padding(Theme.Space.l)
            .disabled(model.phase != .editing)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) { actions }
        .regaScreen()
        .tint(Theme.Colors.action)
        .overlay { if model.phase == .saved { savedOverlay } }
        .animation(Theme.motion(reduce: reduceMotion), value: model.phase)
        .animation(Theme.motion(reduce: reduceMotion), value: model.isLoading)
    }

    // MARK: Preview of what is being saved

    @ViewBuilder
    private var preview: some View {
        if model.isLoading {
            HStack(spacing: Theme.Space.s) {
                ProgressView()
                Text("טוען…")
                    .font(Theme.Fonts.label)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .regaCard(tint: Theme.Colors.sage)
            .accessibilityElement(children: .combine)
        } else if model.content.url != nil || !model.content.images.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                if let url = model.content.url {
                    HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                        Image(systemName: "link")
                            .foregroundStyle(Theme.Colors.action)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: Theme.Space.xs) {
                            Text(url.host() ?? url.absoluteString)
                                .font(Theme.Fonts.cardTitle)
                                .foregroundStyle(Theme.Colors.textPrimary)
                                .lineLimit(2)
                            Text(url.absoluteString)
                                .font(Theme.Fonts.caption)
                                .foregroundStyle(Theme.Colors.textSecondary)
                                .lineLimit(2)
                                .truncationMode(.middle)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }

                if !model.content.images.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Theme.Space.s) {
                            ForEach(model.content.images) { image in
                                thumbnail(image)
                            }
                        }
                    }
                }
            }
            .regaCard(tint: Theme.Colors.sage)
        }
    }

    private func thumbnail(_ image: SharedImage) -> some View {
        Group {
            if let preview = image.thumbnail {
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "photo")
                    .font(.title2)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.Colors.surface)
            }
        }
        .frame(width: 84, height: 84)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                .strokeBorder(Theme.Colors.border, lineWidth: 1)
        )
        .accessibilityLabel(Text("תמונה"))
    }

    // MARK: Actions

    private var actions: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: Theme.Space.s) {
                    saveButton
                    cancelButton
                }
            } else {
                HStack(spacing: Theme.Space.m) {
                    cancelButton
                    saveButton
                }
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .background(Theme.Colors.bg)
    }

    private var saveButton: some View {
        Button {
            model.save()
        } label: {
            if model.phase == .saving {
                ProgressView()
                    .tint(Theme.Colors.textSecondary)
                    .accessibilityLabel(Text("שומר…"))
            } else {
                Text("שמירה")
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!model.canSave)
        .accessibilityIdentifier("share.save")
    }

    private var cancelButton: some View {
        Button("ביטול") {
            model.cancel()
        }
        .buttonStyle(QuietButtonStyle(tint: Theme.Colors.surface))
        .disabled(model.phase != .editing)
        .accessibilityIdentifier("share.cancel")
    }

    // MARK: Confirmation (shown only after the write returned)

    private var savedOverlay: some View {
        ZStack {
            Theme.Colors.bg.opacity(0.92).ignoresSafeArea()
            VStack(spacing: Theme.Space.m) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(Theme.Colors.action)
                    .accessibilityHidden(true)
                Text("נשמר")
                    .font(Theme.Fonts.hero)
                    .foregroundStyle(Theme.Colors.textPrimary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isStaticText)
            .accessibilityIdentifier("share.saved")
        }
        .transition(.opacity)
    }
}
