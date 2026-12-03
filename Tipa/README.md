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
- `TipaTests` — מנוע התקציב, פרסר הטקסט, שמירה, גיבוי/שחזור, ייבוא CSV, מצב טיול, תזכורות.
- `TipaUITests` — 17 זרימות מלאות דרך הממשק בסימולטור (כולל צילומי מסך) וסיור הדגמה מוקלט.
- ה-CI (`.github/workflows/tipa-ios.yml`) מריץ הכול ב-4 עבודות מקבילות על `macos-26` ושומר ראיות ב-`evidence/`:
  [`test-summary.txt`](evidence/test-summary.txt) · [`shots/`](evidence/shots) · [`demo.mp4`](evidence/demo.mp4) · [`motion/`](evidence/motion) (פריימים מהאנימציות) · [`reduce-motion.txt`](evidence/reduce-motion.txt) · [`storekit.txt`](evidence/storekit.txt).
- סטטוס כל פיצ'ר והבדיקה שמוכיחה אותו: [`docs/features.json`](docs/features.json).

### מגבלות ידועות
- **רכישת Pro** נבדקה מול קטלוג StoreKit מקומי בסימולטור iOS 26.2 (עברה: רכישה, שמירה אחרי הפעלה מחדש, ביטול). בסימולטור iOS 26.5 אותה בדיקה מדווחת "skipped" כי StoreKit Test לא נטען שם מ-xcodebuild (תקלה מוכרת). אין מוצר אמיתי ב-App Store Connect, ולכן לא בוצעה רכישת sandbox מול Apple.
- בדיקות הממשק רגישות לתזמון של סימולטור ה-CI: בחלק מהריצות נכשלה בדיקה בודדת (כל פעם אחרת) ועברה בריצה הבאה בלי שינוי בקוד האפליקציה. שתי הריצות האחרונות (910e1db, 4998f5b) ירוקות במלואן.
- לא הורץ על מכשיר פיזי. התראות, Siri/קיצורים ונעילת Face ID לא נבדקו מקצה לקצה.
- האפליקציה לא הוגשה ל-App Store; אין חשבון מפתח מחובר.

## מבנה
| נתיב | תוכן |
|---|---|
| `Tipa/Core` | `BudgetEngine` (חישוב מחזור ויום), `QuickParser` (טקסט חופשי → הוצאה, כולל מטבע זר), קטגוריות, תזכורות, ייצוא וייבוא CSV |
| `Tipa/Models` | מודלי SwiftData, הגדרות, StoreKit 2, נתוני הדגמה |
| `Tipa/Views` | המסכים: היום, יומן, תובנות, תכנון, מה-אם, הגדרות, Pro, אונבורדינג |
| `Tipa/App` | כניסה לאפליקציה, ניתוב, App Intents (Siri / קיצורים) |
| `docs` | נימוק הבחירה, תוכנית מסחרית, טיוטת דף App Store, פרטיות, רשימת פיצ'רים |
| `site` | דף נחיתה (תבנית + סקריפט שמטמיע את צילומי המסך) |
| `ci` | סקריפטי ההרצה של ה-CI |

## הערות תכנון
- **דו-לשוני בקוד:** כל מחרוזת נכתבת פעם אחת בעברית ובאנגלית (`T("…", "…")`), כך שאין מחרוזות לא מתורגמות ואפשר להחליף שפה מתוך ההגדרות. המחיר: לא משתמשים ב-String Catalog של Xcode.
- **זכוכית רק לשכבת הפקדים:** סרגל הלשוניות, כפתורים ו-toast משתמשים ב-Liquid Glass; התוכן (כרטיסים, הטיפה) אטום וקריא.
- **פיקדונות:** הוצאה שסומנה כפיקדון לא נספרת עד שמסמנים "חויב" או "שוחרר".
