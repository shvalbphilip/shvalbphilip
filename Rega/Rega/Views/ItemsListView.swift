import SwiftUI
import SwiftData

/// The five places an item can live. Every item is in exactly one.
enum ItemFilter: String, CaseIterable, Identifiable {
    case active, waiting, reference, done, archived

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .active: return "פעילים"
        case .waiting: return "בהמתנה"
        case .reference: return "לעיון"
        case .done: return "הושלמו"
        case .archived: return "ארכיון"
        }
    }

    /// Singular form for the tag on a search result.
    var tag: LocalizedStringKey {
        switch self {
        case .active: return "פעיל"
        case .waiting: return "בהמתנה"
        case .reference: return "לעיון"
        case .done: return "הושלם"
        case .archived: return "בארכיון"
        }
    }

    static func of(_ item: Item) -> ItemFilter {
        if item.isArchived { return .archived }
        switch item.status {
        case .done: return .done
        case .waiting: return .waiting
        case .active: return item.isReference ? .reference : .active
        }
    }
}

/// "הדברים שלי": everything saved, with search and five simple filters.
struct ItemsListView: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Item.updatedAt, order: .reverse) private var items: [Item]
    @State private var query = ""
    @State private var filter: ItemFilter = .active
    @State private var pendingDelete: Item?

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isSearching: Bool { !trimmedQuery.isEmpty }

    private var visible: [Item] {
        if isSearching {
            let needle = trimmedQuery
            return items.filter { matches($0, needle) }
        }
        return items.filter { ItemFilter.of($0) == filter }
    }

    var body: some View {
        let rows = visible
        List {
            if !isSearching && !items.isEmpty {
                filterChips
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            if rows.isEmpty {
                emptyState
                    .listRowInsets(EdgeInsets(top: Theme.Space.m, leading: Theme.Space.l,
                                              bottom: Theme.Space.m, trailing: Theme.Space.l))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(rows, id: \.id) { item in
                    row(item)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .regaScreen()
        .navigationTitle("הדברים שלי")
        .searchable(text: $query, prompt: "חיפוש")
        .confirmationDialog("למחוק לצמיתות? אי אפשר לבטל מחיקה.",
                            isPresented: deleteDialogShown, titleVisibility: .visible,
                            presenting: pendingDelete) { item in
            Button("מחיקה", role: .destructive) { delete(item) }
            Button("ביטול", role: .cancel) {}
        }
    }

    private var deleteDialogShown: Binding<Bool> {
        Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
    }

    // MARK: Rows

    private func row(_ item: Item) -> some View {
        let place = ItemFilter.of(item)
        let showsTag = isSearching && !(place == .reference && !item.hasNextStep)
        return ItemRow(item: item, statusTag: showsTag ? place.tag : nil,
                       isPinned: model.store.isPinnedToday(item),
                       open: { model.open(item.id) },
                       menu: { actions(for: item) })
            .listRowInsets(EdgeInsets(top: 6, leading: Theme.Space.l, bottom: 6, trailing: Theme.Space.l))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if !item.isArchived {
                    Button { toggleDone(item) } label: {
                        Label(doneTitle(item), systemImage: doneSymbol(item))
                    }
                    .tint(Theme.Colors.swipeAction)
                }
                Button { toggleArchive(item) } label: {
                    Label(archiveTitle(item), systemImage: archiveSymbol(item))
                }
                .tint(Theme.Colors.swipeNeutral)
            }
            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                if canPin(item) {
                    Button { togglePin(item) } label: {
                        Label(pinTitle(item), systemImage: pinSymbol(item))
                    }
                    .tint(Theme.Colors.swipeAction)
                }
            }
            .contextMenu { actions(for: item) }
    }

    /// The same actions for the visible "…" menu and the long-press menu.
    @ViewBuilder
    private func actions(for item: Item) -> some View {
        if canPin(item) {
            Button { togglePin(item) } label: {
                Label(pinTitle(item), systemImage: pinSymbol(item))
            }
        }
        if !item.isArchived {
            Button { toggleDone(item) } label: {
                Label(doneTitle(item), systemImage: doneSymbol(item))
            }
        }
        Button { toggleArchive(item) } label: {
            Label(archiveTitle(item), systemImage: archiveSymbol(item))
        }
        Divider()
        Button(role: .destructive) { pendingDelete = item } label: {
            Label("מחיקה", systemImage: "trash")
        }
    }

    private func canPin(_ item: Item) -> Bool {
        !item.isArchived && item.status != .done && !item.isReference
    }

    private func pinTitle(_ item: Item) -> LocalizedStringKey {
        model.store.isPinnedToday(item) ? "הסרת נעיצה" : "נעיצה להיום"
    }

    private func pinSymbol(_ item: Item) -> String {
        model.store.isPinnedToday(item) ? "pin.slash" : "pin"
    }

    private func doneTitle(_ item: Item) -> LocalizedStringKey {
        item.status == .done ? "פתיחה מחדש" : "לסיים את הפריט"
    }

    private func doneSymbol(_ item: Item) -> String {
        item.status == .done ? "arrow.uturn.backward" : "checkmark"
    }

    private func archiveTitle(_ item: Item) -> LocalizedStringKey {
        item.isArchived ? "הוצאה מהארכיון" : "ארכיון"
    }

    private func archiveSymbol(_ item: Item) -> String {
        item.isArchived ? "tray.and.arrow.up" : "archivebox"
    }

    // MARK: Actions

    private func togglePin(_ item: Item) {
        let pinned = model.store.isPinnedToday(item)
        model.attempt { try model.store.setPinnedToday(item, !pinned) }
    }

    private func toggleDone(_ item: Item) {
        model.attempt {
            if item.status == .done {
                try model.store.reopen(item)
                model.say(String(localized: "הפריט נפתח מחדש"))
            } else {
                let undo = try model.store.finish(item)
                model.say(undo)
                model.hapticSuccess()
            }
        }
    }

    private func toggleArchive(_ item: Item) {
        model.attempt {
            if item.isArchived {
                try model.store.unarchive(item)
                model.say(String(localized: "הפריט הוצא מהארכיון"))
            } else {
                let undo = try model.store.archive(item)
                model.say(undo)
            }
        }
    }

    private func delete(_ item: Item) {
        model.attempt {
            try model.store.delete(item)
            model.say(String(localized: "הפריט נמחק"))
        }
    }

    // MARK: Search

    private func matches(_ item: Item, _ needle: String) -> Bool {
        var fields = [item.title, item.nextStep]
        for source in item.sources {
            fields.append(source.text)
            if let url = source.urlString { fields.append(url) }
            if let ocr = source.ocrText { fields.append(ocr) }
            if let transcript = source.transcript { fields.append(transcript) }
        }
        fields.append(contentsOf: item.notes.map(\.text))
        return fields.contains {
            $0.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    // MARK: Filters

    private var filterChips: some View {
        // Wraps instead of scrolling sideways, so every filter (and the selected one) is always visible.
        ItemFlowLayout(spacing: Theme.Space.s) {
            ForEach(ItemFilter.allCases) { option in
                ChipButton(title: option.title, isSelected: filter == option) { filter = option }
                    .accessibilityIdentifier("items.filter.\(option.rawValue)")
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Empty states

    @ViewBuilder
    private var emptyState: some View {
        if items.isEmpty {
            EmptyStateCard(symbol: "tray", tint: Theme.Colors.sage,
                           title: "כאן יישמרו הדברים שלך",
                           message: "מחשבה, קישור, צילום או הקלטה — כל מה שתרצה לחזור אליו, עם הצעד הבא אם יש כזה.",
                           identifier: "items.empty") {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Button("לשמור משהו") { model.showCapture = true }
                        .buttonStyle(PrimaryButtonStyle())
                    Button("להוסיף דוגמאות") { DemoData.seed(into: model.store) }
                        .buttonStyle(QuietButtonStyle(tint: Theme.Colors.bg))
                }
            }
        } else if isSearching {
            EmptyStateCard(symbol: "magnifyingglass", tint: Theme.Colors.lilac,
                           title: "לא נמצאו תוצאות",
                           message: "לא מצאנו את ״\(trimmedQuery)״ בכותרות, בצעדים, במקורות או בהערות.",
                           identifier: "items.empty") { EmptyView() }
        } else {
            EmptyStateCard(symbol: emptySymbol, tint: Theme.Colors.peach,
                           title: emptyTitle, message: emptyMessage,
                           identifier: "items.empty") { EmptyView() }
        }
    }

    private var emptySymbol: String {
        switch filter {
        case .active: return "leaf"
        case .waiting: return "hourglass"
        case .reference: return "book"
        case .done: return "checkmark.circle"
        case .archived: return "archivebox"
        }
    }

    private var emptyTitle: LocalizedStringKey {
        switch filter {
        case .active: return "אין כרגע דברים פעילים"
        case .waiting: return "שום דבר לא ממתין"
        case .reference: return "אין כאן חומר לעיון"
        case .done: return "עוד לא הושלם כאן דבר"
        case .archived: return "הארכיון ריק"
        }
    }

    private var emptyMessage: LocalizedStringKey {
        switch filter {
        case .active: return "דבר חדש שתשמור יופיע כאן."
        case .waiting: return "כשתעביר משהו להמתנה מהמסך שלו, הוא יחכה כאן עד המועד שתבחר."
        case .reference: return "דברים שתשמור ״לעיון בלבד״ יופיעו כאן, בלי צעד הבא."
        case .done: return "דברים שתסיים יישמרו כאן, ותמיד אפשר לפתוח אותם מחדש."
        case .archived: return "דברים שתעביר לארכיון יישמרו כאן, מחוץ לדרך."
        }
    }
}
