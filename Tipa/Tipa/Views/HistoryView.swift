import SwiftUI
import SwiftData

struct HistoryView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var router: AppRouter
    @Environment(\.modelContext) private var ctx
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]

    @State private var query = ""
    @State private var filter = "all"   // all | holds | <categoryID>

    private var filtered: [Expense] {
        expenses.filter { e in
            let matchesFilter: Bool
            switch filter {
            case "all": matchesFilter = true
            case "holds": matchesFilter = e.holdRaw == 1 || e.holdRaw == 2
            default: matchesFilter = e.categoryID == filter
            }
            guard matchesFilter else { return false }
            let q = QuickParser.normalize(query)
            if q.isEmpty { return true }
            return e.displayTitle.lowercased().contains(q) || e.category.name.lowercased().contains(q)
                || e.note.lowercased().contains(q) || Money.plain(e.amount).contains(q)
        }
    }

    private var groups: [(key: String, date: Date, items: [Expense])] {
        let dict = Dictionary(grouping: filtered) { $0.date.dayKey }
        let rows: [(key: String, date: Date, items: [Expense])] = dict.map { (key: $0.key, date: $0.value[0].date.startOfDay, items: $0.value) }
        return rows.sorted { $0.date > $1.date }
    }

    private var usedCategories: [SpendCategory] {
        let ids = Set(expenses.map(\.categoryID))
        return SpendCategory.all.filter { ids.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if expenses.isEmpty {
                    ContentUnavailableView {
                        Label(T("היומן ריק", "Nothing here yet"), systemImage: "drop")
                    } description: {
                        Text(T("כל הוצאה שתרשמו תופיע כאן, מסודרת לפי ימים.", "Every expense you log shows up here, grouped by day."))
                    } actions: {
                        Button(T("הוצאה ראשונה", "Log the first one")) { router.add() }.buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        Section {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    filterChip("all", T("הכול", "All"), nil)
                                    filterChip("holds", T("פיקדונות", "Holds"), "hourglass")
                                    ForEach(usedCategories) { c in filterChip(c.id, c.name, c.symbol, tint: c.color) }
                                }
                                .padding(.horizontal, 16)
                            }
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                        }
                        if groups.isEmpty {
                            ContentUnavailableView.search(text: query)
                                .listRowBackground(Color.clear)
                        }
                        ForEach(groups, id: \.key) { g in
                            Section {
                                ForEach(g.items) { e in
                                    Button { router.edit(e) } label: { ExpenseRow(expense: e) }
                                        .buttonStyle(.plain)
                                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                            Button(role: .destructive) { deleteExpense(e, ctx: ctx, router: router) } label: {
                                                Label(T("מחיקה", "Delete"), systemImage: "trash")
                                            }.tint(.red)
                                        }
                                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                            if e.isPendingHold {
                                                Button { e.holdRaw = 0; try? ctx.save() } label: { Label(T("חויב", "Charged"), systemImage: "creditcard") }.tint(Theme.warn)
                                                Button { e.holdRaw = 2; try? ctx.save() } label: { Label(T("שוחרר", "Released"), systemImage: "checkmark") }.tint(Theme.good)
                                            } else {
                                                Button {
                                                    ctx.insert(Expense(amount: e.amount, title: e.title, categoryID: e.categoryID, date: AppClock.now, holdRaw: e.isIncome ? 3 : 0))
                                                    try? ctx.save()
                                                    router.dripTick += 1
                                                } label: { Label(T("שוב היום", "Again today"), systemImage: "arrow.clockwise") }.tint(Theme.accent)
                                            }
                                        }
                                        .listRowBackground(Theme.card.opacity(0.92))
                                }
                            } header: {
                                HStack {
                                    Text(g.date.relativeDayTitle())
                                    Spacer()
                                    Text(Money.string(g.items.filter(\.isCounted).reduce(0) { $0 + $1.amount }, decimals: true))
                                }
                                .font(.subheadline.weight(.semibold))
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .searchable(text: $query, prompt: T("חיפוש לפי שם, קטגוריה או סכום", "Search name, category or amount"))
                    .animation(.default, value: filter)
                }
            }
            .background(AppBackground())
            .navigationTitle(T("יומן", "Log"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { router.add() } label: { Image(systemName: "plus") }
                        .accessibilityLabel(T("הוספת הוצאה", "Add expense"))
                }
            }
        }
    }

    private func filterChip(_ id: String, _ title: String, _ symbol: String?, tint: Color = Theme.accent) -> some View {
        Button { filter = id } label: { Chip(text: title, symbol: symbol, selected: filter == id, tint: tint) }
            .buttonStyle(.plain)
            .accessibilityIdentifier("filter-\(id)")
    }
}
