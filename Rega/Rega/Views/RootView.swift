import SwiftUI
import UIKit

/// The shell: two tabs, each with its own navigation stack, the floating add button,
/// the capture and settings sheets, and the toast.
struct RootView: View {
    @Environment(AppModel.self) private var model
    /// Room the toast leaves for the add button on root screens; grows with the text size.
    @ScaledMetric(relativeTo: .headline) private var addClearance: CGFloat = 76

    init() {
        // The system large title, in the same rounded voice as the rest of the headings.
        let size = UIFont.preferredFont(forTextStyle: .largeTitle).pointSize
        let system = UIFont.systemFont(ofSize: size, weight: .semibold)
        let rounded = system.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) }
        UINavigationBar.appearance().largeTitleTextAttributes = [.font: rounded ?? system]
    }

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            NavigationStack(path: $model.nowPath) {
                NowView()
                    .rootChrome()
                    .navigationDestination(for: UUID.self) { ItemDetailView(itemID: $0) }
            }
            .tabItem { Label("עכשיו", systemImage: "sun.horizon") }
            .tag(AppTab.now)

            NavigationStack(path: $model.itemsPath) {
                ItemsListView()
                    .rootChrome()
                    .navigationDestination(for: UUID.self) { ItemDetailView(itemID: $0) }
            }
            .tabItem { Label("הדברים שלי", systemImage: "tray.full") }
            .tag(AppTab.items)
        }
        .overlay(alignment: .bottom) {
            ToastHost()
                .padding(.horizontal, Theme.Space.l)
                .padding(.bottom, toastBottomPadding)
        }
        .sheet(isPresented: $model.showCapture) {
            CaptureSheet()
                .environment(model)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $model.showSettings) {
            SettingsView()
                .environment(model)
        }
    }

    /// Above the tab bar; on root screens also above the add button.
    private var toastBottomPadding: CGFloat {
        let onRoot = (model.tab == .now ? model.nowPath : model.itemsPath).isEmpty
        return 64 + (onRoot ? addClearance : 0)
    }
}

// MARK: Root screen chrome

private struct RootChrome: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content
            // An inset (not an overlay) so the last row can always scroll clear of the button.
            .safeAreaInset(edge: .bottom, alignment: .trailing, spacing: 0) {
                AddButton { model.showCapture = true }
                    .padding(.horizontal, Theme.Space.l)
                    .padding(.vertical, Theme.Space.m)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { model.showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("הגדרות")
                    .accessibilityIdentifier("settings.button")
                }
            }
    }
}

private extension View {
    /// Floating add button and the settings entry, shared by both root screens.
    func rootChrome() -> some View { modifier(RootChrome()) }
}

private struct AddButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("הוספה", systemImage: "plus")
                .font(.headline)
                .foregroundStyle(Theme.Colors.onAction)
                .padding(.horizontal, Theme.Space.xl)
                .padding(.vertical, Theme.Space.m)
                .frame(minHeight: Theme.minTap)
                .background(Theme.Colors.action, in: Capsule(style: .continuous))
                .shadow(color: Theme.Colors.textPrimary.opacity(0.18), radius: 10, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("add.button")
    }
}

// MARK: Shared empty state

/// A calm empty state: a small symbol, one sentence of explanation and the useful next action.
struct EmptyStateCard<Actions: View>: View {
    let symbol: String
    var tint: Color = Theme.Colors.peach
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    let identifier: String
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            Image(systemName: symbol)
                .font(.title)
                .foregroundStyle(Theme.Colors.textPrimary)
                .padding(Theme.Space.l)
                .background(tint, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text(title)
                    .font(Theme.Fonts.hero)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .font(Theme.Fonts.body)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            actions()
        }
        .regaCard(padding: Theme.Space.xl)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}
