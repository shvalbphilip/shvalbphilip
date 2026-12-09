import SwiftUI
import UIKit

/// Principal class of the share extension (see RegaShare/Info.plist). Hosts the SwiftUI sheet.
/// No network, no AI, and it does not need the main app to be running: it only writes a capture
/// into the shared App Group container, which the app imports the next time it opens.
final class ShareViewController: UIViewController {
    private var model: ShareViewModel?
    /// True once the host was told the request is over (saved or cancelled). It must be told exactly once.
    private var didFinish = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(Theme.Colors.bg)
        // No swipe-to-dismiss: only "שמירה" or "ביטול" close the sheet, so a typed note is not lost by accident
        // and the host always gets an answer.
        isModalInPresentation = true

        let model = ShareViewModel(
            onDone: { [weak self] in
                guard let self, !self.didFinish else { return }
                self.didFinish = true
                self.extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
            },
            onCancel: { [weak self] in
                self?.cancelRequestIfNeeded()
            }
        )
        self.model = model

        let host = UIHostingController(rootView: ShareView(model: model))
        host.view.backgroundColor = .clear
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        host.didMove(toParent: self)

        let items = (extensionContext?.inputItems ?? []).compactMap { $0 as? NSExtensionItem }
        Task { await model.load(from: items) }
    }

    /// Safety net: if the sheet goes away by any other route, the request is still ended.
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        cancelRequestIfNeeded()
    }

    private func cancelRequestIfNeeded() {
        guard !didFinish else { return }
        didFinish = true
        extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
    }
}
