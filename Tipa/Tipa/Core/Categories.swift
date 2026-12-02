import SwiftUI

struct SpendCategory: Identifiable, Hashable {
    let id: String
    let he: String
    let en: String
    let symbol: String
    let hex: UInt
    let keywords: [String]

    var name: String { T(he, en) }
    var color: Color { Color(hex: hex) }

    static let all: [SpendCategory] = [
        .init(id: "groceries", he: "מזון ומכולת", en: "Groceries", symbol: "cart.fill", hex: 0x34C77B,
              keywords: ["סופר", "מכולת", "מינימרקט", "שופרסל", "רמי לוי", "ויקטורי", "יוחננוף", "טיב טעם", "am:pm", "ampm", "ירקות", "פירות", "לחם", "חלב", "קניות לבית", "supermarket", "grocery", "groceries", "market", "minimarket"]),
        .init(id: "eatout", he: "אוכל בחוץ ובילוי", en: "Eating out", symbol: "fork.knife", hex: 0xFF8A3D,
              keywords: ["קפה", "מסעדה", "בר", "בירה", "פיצה", "המבורגר", "סושי", "וולט", "wolt", "תן ביס", "10bis", "משלוח", "ארוחה", "פלאפל", "שווארמה", "ארומה", "קופיקס", "מאפה", "מאפייה", "גלידה", "חומוס", "סביח", "טוסט", "coffee", "restaurant", "bar", "beer", "pizza", "lunch", "dinner", "cafe", "burger", "drinks", "מועדון", "הופעה", "קולנוע", "סרט"]),
        .init(id: "transit", he: "תחבורה ציבורית", en: "Transit", symbol: "tram.fill", hex: 0x3D8BFF,
              keywords: ["רכבת", "אוטובוס", "רב קו", "רב-קו", "רבקו", "מונית שירות", "train", "bus", "metro", "subway", "tram"]),
        .init(id: "rides", he: "תחבורה שיתופית", en: "Rides", symbol: "scooter", hex: 0x9B6BFF,
              keywords: ["bird", "lime", "קורקינט", "מונית", "gett", "גט", "יאנגו", "yango", "uber", "taxi", "scooter", "אופניים", "תל אופן"]),
        .init(id: "car", he: "רכב ודלק", en: "Car & fuel", symbol: "fuelpump.fill", hex: 0x5E6B7A,
              keywords: ["דלק", "חניה", "חנייה", "פנגו", "pango", "סלופארק", "טסט", "מוסך", "fuel", "gas", "parking", "כביש 6"]),
        .init(id: "home", he: "דיור וחשבונות", en: "Home & bills", symbol: "house.fill", hex: 0xC98A4B,
              keywords: ["שכירות", "שכר דירה", "ארנונה", "חשמל", "מים", "גז", "אינטרנט", "סלולר", "ועד בית", "rent", "electricity", "internet", "water bill"]),
        .init(id: "health", he: "בריאות ופארם", en: "Health", symbol: "cross.case.fill", hex: 0xFF5C7A,
              keywords: ["סופר פארם", "סופרפארם", "פארם", "תרופה", "תרופות", "רופא", "קופת חולים", "מרפאה", "שיניים", "pharmacy", "doctor", "medicine", "dentist"]),
        .init(id: "shopping", he: "קניות וטיפוח", en: "Shopping", symbol: "bag.fill", hex: 0xE85DC2,
              keywords: ["בגדים", "בגד", "נעליים", "זארה", "zara", "מספרה", "תספורת", "קוסמטיקה", "amazon", "אמזון", "עלי אקספרס", "aliexpress", "shein", "שיין", "clothes", "haircut", "shoes", "איקאה", "ikea"]),
        .init(id: "digital", he: "מנויים ודיגיטל", en: "Subscriptions", symbol: "play.rectangle.fill", hex: 0x2CC6D6,
              keywords: ["נטפליקס", "netflix", "spotify", "ספוטיפיי", "icloud", "adobe", "אדובי", "youtube", "יוטיוב", "chatgpt", "claude", "מנוי", "subscription", "disney", "prime", "אפליקציה"]),
        .init(id: "hobby", he: "תחביבים ויצירה", en: "Hobbies", symbol: "guitars.fill", hex: 0xF2B632,
              keywords: ["גיטרה", "מיתרים", "אולפן", "הקלטה", "guitar", "strings", "studio", "plugin", "משחק", "game", "חדר כושר", "gym", "ספורט"]),
        .init(id: "gifts", he: "מתנות ותרומות", en: "Gifts", symbol: "gift.fill", hex: 0xFF6B57,
              keywords: ["מתנה", "תרומה", "פרחים", "gift", "donation", "flowers", "יום הולדת"]),
        .init(id: "learn", he: "לימודים", en: "Education", symbol: "book.fill", hex: 0x5B7CFA,
              keywords: ["קורס", "ספר", "שיעור", "course", "book", "lesson", "udemy", "לימודים"]),
        .init(id: "other", he: "אחר", en: "Other", symbol: "circle.grid.2x2.fill", hex: 0x8E9AAB, keywords: []),
    ]

    static let byID: [String: SpendCategory] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    static func get(_ id: String) -> SpendCategory { byID[id] ?? byID["other"]! }
}

extension Color {
    init(hex: UInt, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
    /// Light/dark adaptive color.
    init(light: UInt, dark: UInt) {
        self.init(UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: dark)) : UIColor(Color(hex: light)) })
    }
}
