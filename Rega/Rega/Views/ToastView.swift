import SwiftUI
import UIKit

/// Shows `model.toast`, announces it to VoiceOver and clears it after a few seconds.
struct ToastHost: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var transition: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity)
    }

    var body: some View {
        ZStack {
            if let toast = model.toast {
                ToastView(
                    toast: toast,
                    onUndo: {
                        toast.undo?()
                        model.toast = nil
                    },
                    onClose: { model.toast = nil }
                )
                .id(toast.id)
                .transition(transition)
                .task(id: toast.id) { await announceThenDismiss(toast) }
            }
        }
        .animation(Theme.motion(reduce: reduceMotion), value: model.toast?.id)
    }

    private func announceThenDismiss(_ toast: Toast) async {
        let voiceOver = UIAccessibility.isVoiceOverRunning
        if voiceOver {
            UIAccessibility.post(notification: .announcement, argument: toast.message)
        }
        // With VoiceOver the undo button needs time to be reached.
        try? await Task.sleep(for: .seconds(voiceOver ? 20 : 5))
        guard !Task.isCancelled, model.toast?.id == toast.id else { return }
        model.toast = nil
    }
}

struct ToastView: View {
    let toast: Toast
    let onUndo: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.s) {
            Image(systemName: toast.isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(toast.isError ? Theme.Colors.danger : Theme.Colors.action)
                .accessibilityHidden(true)
            Text(toast.message)
                .font(Theme.Fonts.label)
                .foregroundStyle(Theme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if toast.undo != nil {
                Button("action.undo", action: onUndo)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.Colors.action)
                    .padding(.horizontal, Theme.Space.s)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    .accessibilityIdentifier("toast.undo")
            }
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("סגירה")
        }
        .buttonStyle(.plain)
        .padding(.leading, Theme.Space.l)
        .padding(.trailing, Theme.Space.xs)
        .padding(.vertical, Theme.Space.xs)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                .strokeBorder(Theme.Colors.border, lineWidth: 1)
        )
        .shadow(color: Theme.Colors.textPrimary.opacity(0.14), radius: 14, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("toast")
    }
}
