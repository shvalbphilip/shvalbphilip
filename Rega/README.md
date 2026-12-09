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

VERIFICATION_PLACEHOLDER
