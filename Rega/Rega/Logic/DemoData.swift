import Foundation
import SwiftData

/// Sample items so the app can be explored before anything real is saved.
/// Every item is marked `isDemo`, says in its title that it is an example, and is removed in one action
/// (`ItemStore.deleteDemoItems()`). Nothing here describes a real person.
enum DemoData {

    /// Adds the examples once. Does nothing when demo items already exist.
    @MainActor
    static func seed(into store: ItemStore) {
        let existing = FetchDescriptor<Item>(predicate: #Predicate { $0.isDemo })
        guard let found = try? store.context.fetch(existing), found.isEmpty else { return }

        let now = store.now()
        var created: [Item] = []
        do {
            // An idea with a decision and a short next step.
            created.append(try store.create(
                title: String(localized: "דוגמה: רעיון לריל על קפה של בוקר"),
                sources: [.text(String(localized: "דוגמה לרעיון ששמרת: ריל קצר שמתחיל בהכנת קפה ועובר לשולחן העבודה."))],
                nextStep: String(localized: "לצלם שלוש פתיחות"),
                minutes: 10,
                decision: String(localized: "לפתוח את הריל בהכנת קפה"),
                createdAt: now.addingTimeInterval(-3)))

            // A small errand.
            created.append(try store.create(
                title: String(localized: "דוגמה: להחזיר חבילה בדואר"),
                sources: [.text(String(localized: "דוגמה לסידור קטן: החבילה ליד הדלת, צריך לארוז ולהדביק מדבקת החזרה."))],
                nextStep: String(localized: "לארוז את החבילה ולהדביק את המדבקה"),
                minutes: 5,
                createdAt: now.addingTimeInterval(-2)))

            // Something saved without a step yet.
            created.append(try store.create(
                title: String(localized: "דוגמה: רשימת שאלות לפגישה"),
                sources: [.text(String(localized: "דוגמה לפריט בלי צעד הבא: אפשר להוסיף צעד כשיודעים מה הוא."))],
                createdAt: now.addingTimeInterval(-1)))

            // A link kept for reading only.
            if let url = URL(string: "https://example.com") {
                created.append(try store.create(
                    title: String(localized: "דוגמה: קישור לקרוא אחר כך"),
                    sources: [.link(url, caption: String(localized: "דוגמה לקישור ששמרת לעיון בלבד."))],
                    isReference: true,
                    createdAt: now))
            }
        } catch {
            // Whatever was created is still marked below, so it stays removable as demo content.
        }

        guard !created.isEmpty else { return }
        for item in created { item.isDemo = true }
        try? store.context.save()
    }
}
