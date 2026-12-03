# טיפה · Tipa

**כמה נשאר לי להיום?** אפליקציית iPhone נייטיב (SwiftUI, iOS 26, Liquid Glass) שהופכת תקציב חודשי למספר יומי אחד.
רושמים הוצאה בשתי שניות (`קפה 14`), והטיפה מתעדכנת. הכול נשמר על המכשיר — בלי חשבון, בלי שרת ובלי חיבור לבנק.

## הפעלה (Mac עם Xcode 26 ומעלה)
```bash
cd Tipa
open Tipa.xcodeproj        # הפרויקט נוצר ונשמר על ידי ה-CI
# בחרו סימולטור iPhone (iOS 26) ולחצו ⌘R
```
אם `Tipa.xcodeproj` חסר או לא מעודכן: `brew install xcodegen && xcodegen generate`.

להרצה על מכשיר אמיתי: ב-Xcode ← Target "Tipa" ← Signing & Capabilities ← בחרו Team (Apple ID חינמי מספיק להתקנה אישית ל-7 ימים).

נתוני הדגמה: הגדרות ← "טעינת נתוני הדגמה". פתיחת Pro בלי תשלום ב-build של פיתוח: הגדרות ← "Developer: unlock Pro".

## בדיקות
```bash
xcodebuild test -project Tipa.xcodeproj -scheme Tipa \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO
```
- `TipaTests` — מנוע התקציב, פרסר הטקסט, שמירה, גיבוי/שחזור, תזכורות, ורכישת StoreKit מול קובץ בדיקה מקומי.
- `TipaUITests` — זרימות מלאות דרך הממשק בסימולטור, כולל צילומי מסך.
- תוצאות הריצה האחרונה: [`evidence/test-summary.txt`](evidence/test-summary.txt) · צילומי מסך: [`evidence/shots`](evidence/shots).

## מבנה
| נתיב | תוכן |
|---|---|
| `Tipa/Core` | `BudgetEngine` (חישוב מחזור ויום), `QuickParser` (טקסט חופשי → הוצאה), קטגוריות, תזכורות, ייצוא |
| `Tipa/Models` | מודלי SwiftData, הגדרות, StoreKit 2, נתוני הדגמה |
| `Tipa/Views` | המסכים: היום, יומן, תובנות, תכנון, מה-אם, הגדרות, Pro, אונבורדינג |
| `Tipa/App` | כניסה לאפליקציה, ניתוב, App Intents (Siri / קיצורים) |
| `docs` | נימוק הבחירה, תוכנית מסחרית, פרטיות, רשימת פיצ'רים |

## הערות תכנון
- **דו-לשוני בקוד:** כל מחרוזת נכתבת פעם אחת בעברית ובאנגלית (`T("…", "…")`), כך שאין מחרוזות לא מתורגמות ואפשר להחליף שפה מתוך ההגדרות. המחיר: לא משתמשים ב-String Catalog של Xcode.
- **זכוכית רק לשכבת הפקדים:** סרגל הלשוניות, כפתורים ו-toast משתמשים ב-Liquid Glass; התוכן (כרטיסים, הטיפה) אטום וקריא.
- **פיקדונות:** הוצאה שסומנה כפיקדון לא נספרת עד שמסמנים "חויב" או "שוחרר".
