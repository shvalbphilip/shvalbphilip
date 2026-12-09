# רגע

אפליקציית iPhone אישית: להמשיך מאיפה שעצרתי. Swift + SwiftUI + SwiftData, בלי חשבון ובלי שרת. המפרט ב־[SPEC.md](SPEC.md).

## פתיחה ובנייה במק

דרוש Xcode 26 (נבדק עם 26.6). יעד מינימלי: iOS 18.0.

```bash
cd Rega
open Rega.xcodeproj          # הפרויקט שמור במאגר; נוצר מ-project.yml
# לאחר שינוי ב-project.yml:  brew install xcodegen && xcodegen generate
```

הרצה בסימולטור: בחר את הסכמה `Rega` ומכשיר iPhone, ואז Run.

בנייה ובדיקות משורת הפקודה (אותן פקודות שה־CI מריץ):

```bash
xcodebuild build-for-testing -project Rega.xcodeproj -scheme Rega \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath dd CODE_SIGN_IDENTITY=-
xcodebuild test-without-building -project Rega.xcodeproj -scheme Rega \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath dd -parallel-testing-enabled NO
```

## התקנה על האייפון שלך

לא בוצעה ולא נבדקה מכאן (אין גישה למק או למכשיר). השלבים:

1. ב־Xcode: Settings ← Accounts, להתחבר עם Apple ID.
2. ליעדים `Rega` ו־`RegaShare`: Signing & Capabilities ← לבחור Team. אם מזהה החבילה תפוס, לשנות את `app.rega.Rega` (ובהתאם `app.rega.Rega.share`) ב־`project.yml`.
3. App Group: שני היעדים משתמשים ב־`group.app.rega.Rega`. אם משנים אותו, לעדכן בשני קובצי ה־entitlements וב־`Shared/CaptureInbox.swift`. בלי App Group זהה בשני היעדים השיתוף יציג ״אין גישה לאחסון המשותף״.
4. לחבר את האייפון, לבחור אותו כיעד, Run. בחשבון Apple חינמי ההתקנה תקפה 7 ימים.
5. במכשיר: Settings ← General ← VPN & Device Management ← לאשר את המפתח.

שפת הממשק נקבעת לפי שפת המכשיר (עברית או אנגלית); אפשר לבחור לאפליקציה שפה נפרדת בהגדרות iOS.

## מבנה

| תיקייה | תוכן |
|---|---|
| `Rega/Models` | מודל SwiftData: `Item`, `SourceEntry`, `ProgressNote` |
| `Rega/Logic` | `ItemStore` (כל שינוי בנתונים), `NowEngine` (כללי ״עכשיו״), `InboxImporter`, `TextHints` |
| `Rega/Services` | התראות, הקלטה, תמלול, OCR, הצעות AI, Keychain |
| `Rega/DesignSystem` | טוקנים סמנטיים ורכיבים משותפים; הצבעים ב־`Assets.xcassets` (בהיר + כהה) |
| `Rega/Views` | המסכים |
| `Shared` | קוד משותף לאפליקציה ולהרחבה: תיבת הקליטה ב־App Group, קטלוג המחרוזות |
| `RegaShare` | Share Extension |
| `RegaTests`, `RegaUITests` | בדיקות יחידה ותרחישי UI |
| `ci`, `evidence` | סקריפטי ה־CI והראיות מהריצה האחרונה |

## מצב האימות

הראיות נוצרות ב־GitHub Actions (`.github/workflows/rega-ios.yml`, רץ על `macos-26`) ונשמרות ב־`evidence/`:
`toolchain.txt`, `build.txt`, `test-summary.txt`, `failures.txt`, `share-extension.txt` ו־`shots/`.

ריצה אחרונה: Xcode 26.6, סימולטור iPhone 17 Pro עם iOS 26.5.

**נבדק בפועל ועבר**

- build לכל ארבעת היעדים (`TEST BUILD SUCCEEDED`), כולל הטמעת `RegaShare.appex` באפליקציה.
- 204 בדיקות יחידה, 0 כשלים: שמירה והתמדה במסד על דיסק, מעברי מצב וביטול, תזכורות מול מתזמן מדומה (קביעה, הזזה, ביטול בהשלמה / ארכוב / מחיקה, סירוב הרשאה), כללי ״עכשיו״, ייבוא ללא כפילות, חוקי הטקסט, וזמינות מכל ה־App Group בתוך האפליקציה.
- 6 תרחישי UI בסימולטור, בעברית:
  - התקנה נקייה ← שמירת פתק עברי קצר: הבדיקה כולה, כולל עליית האפליקציה והקלדה אוטומטית, 27.9 שניות; שתי הקשות; בלי בקשת הרשאה.
  - המשפט ״החלטתי לפתוח את הריל בהכנת קפה; הצעד הבא הוא לצלם שלוש פתיחות״ ← סגירה ופתיחה ← מוצגים ההחלטה ״לפתוח את הריל בהכנת קפה״ והצעד ״לצלם שלוש פתיחות״ ← השלמת הצעד ← צעד חדש ← סיום הפריט ← מופיע ב״הושלמו״ אחרי פתיחה נוספת.
  - שיתוף טקסט מתפריט השיתוף של iOS דרך ההרחבה האמיתית ← נשמר ← יובא פעם אחת בלבד גם אחרי שתי פתיחות.
  - מסכים מרכזיים במצב כהה, בכתב גדול (Accessibility L) ובאנגלית.
- צילומי מסך מהריצה: `evidence/shots/`.

**לא נבדק**

- התקנה והרצה על מכשיר אמיתי, חתימה עם Team.
- שיתוף קישור מ־Safari ותמונה מ־Photos דרך תפריט השיתוף (הייבוא שלהם נבדק רק בבדיקות יחידה), ושיתוף כשהאפליקציה סגורה לגמרי (בבדיקה היא הייתה ברקע).
- התראה אמיתית: הופעה, הקשה שפותחת את הפריט, ובקשת ההרשאה של המערכת.
- הקלטה, השמעה ותמלול (אין מיקרופון בסימולטור של ה־CI); OCR על תמונה אמיתית.
- הצעות AI: במכשיר (Foundation Models) ובשירות החיצוני. הקוד נבנה, אך לא הופעל מול מודל.
- VoiceOver, Reduce Motion, מסך קטן (320pt), ו־iOS 18–25 (הסימולטור היחיד היה 26.5).
- כשל שמירה אמיתי של המסד (אין דרך לכפות אותו בבדיקה).

**מגבלות ידועות**

- Apple Intelligence ו־OCR של Vision אינם תומכים בעברית כיום; האפליקציה בודקת זאת בזמן ריצה ומציגה הסבר.
- מדידת 30 השניות נעשתה באוטומציה עם פתק קצר; המשפט הארוך עם אישור שתי הצעות ארך 40–71 שניות באוטומציה, בעיקר בגלל קצב ההקלדה שלה.
