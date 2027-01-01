<img src="images/icon.png" width="128" alt="האייקון של NightShield">

# NightShield

אפליקציה לשורת התפריטים של המק, שמשלבת גוון חם למסך עם שמירה על המק ער.

> **נבנה בעזרת AI.** הקוד, העיצוב והטקסטים כאן נכתבו בעזרת כלי בינה מלאכותית, בהם Claude של Anthropic. הרעיון, הבקשות והבדיקות בשימוש היומיומי הם שלי, ואני לא לוקח קרדיט על כתיבת הקוד.
>
> [English below](#english)

<img src="images/window.png" width="320" alt="החלון של NightShield">

## מה היא עושה
- **גוון חם ועמעום:** ארבעה מצבים מוכנים (Soft, Study, Evening, Night) ומחוונים לכוונון עדין.
- **Caffeine:** משאיר את המסך והמק ערים, עם כפתור Timer לבחירת זמן: 15 או 30 דקות, שעה, שעתיים או כל מספר דקות.
- **Lid Closed:** המק ממשיך לעבוד גם כשהמכסה סגור, עם אותו כפתור Timer. המצב נכבה לבד בסוללה חלשה: 10%, או אחוז אחר שבוחרים ב-Settings.
- **לוח זמנים:** הגוון נדלק ונכבה לבד לפי שעות, ובוחרים את עוצמתו באותו מסך ב-Settings.
- **הפעלה בכניסה למק:** דרך חלון Settings.

![חלון Settings](images/settings.png)

## התקנה
צריך מק עם שבב Apple, macOS 13 ומעלה, וכלי הפיתוח של Apple (`xcode-select --install`).

```bash
./build.sh
```

הפקודה יוצרת את `NightShield.app` בתיקייה `build.noindex`. סוגרים את NightShield אם היא פתוחה, גוררים את הקובץ לתיקיית Applications ופותחים משם.

## מה יש כאן
| קובץ | תפקיד |
|---|---|
| `NightShield.swift` | כל הקוד של האפליקציה |
| `Info.plist` | שם, מזהה ומספר גרסה |
| `AppIcon.icns` | האייקון |
| `make-icon.swift`, `build-icon.sh` | ציור האייקון מחדש מתוך הקוד |
| `build.sh` | בניית האפליקציה |
| `CHANGELOG.md` | מה השתנה בכל גרסה |
| `LICENSE`, `THIRD-PARTY-NOTICES.md` | הרישיון, והקרדיט לנוסחת הצבע |

## תיעוד
- [איך האפליקציה בנויה](docs/ARCHITECTURE.md)
- [בנייה, בדיקה ותחזוקה](docs/DEVELOPMENT.md)
- [זכויות יוצרים וקרדיטים](docs/COPYRIGHT.md)
- [מה השתנה בכל גרסה](CHANGELOG.md)

## טוב לדעת
- זה פרויקט אישי, והוא מסופק כמו שהוא, בלי אחריות.
- Lid Closed משנה הגדרת שינה של המערכת ולכן מבקש סיסמת מנהל פעם אחת, בהדלקה הראשונה. האישור מכסה רק את ההדלקה והכיבוי שלו, ואפשר לבטל אותו ב-Settings. לא כדאי להכניס את המק לתיק כשהמצב דלוק, כי הוא עלול להתחמם.
- הכיבוי האוטומטי בסוללה חלשה נבדק בהדמיה, ועדיין לא עם סוללה שמתרוקנת באמת.
- נוסחת הצבע מבוססת על [החישוב שפרסם Tanner Helland](https://tannerhelland.com/2012/09/18/convert-temperature-rgb-algorithm-code.html), מתוך PhotoDemon, ברישיון BSD.

## רישיון
[MIT](LICENSE). נוסחת הצבע נשארת תחת [רישיון BSD של Tanner Helland](THIRD-PARTY-NOTICES.md).

## English
NightShield is a macOS menu bar app that combines a warm screen tint with keeping your Mac awake.

- **Tint and dimming:** four presets plus sliders.
- **Caffeine:** keeps the screen and Mac awake, with an optional timer: 15 or 30 minutes, 1 or 2 hours, or any number of minutes.
- **Lid Closed:** keeps the Mac running with the lid shut, with the same timer, and turns itself off on low battery: at 10%, or another level set in Settings.
- **Night schedule**, with its hours and tint set in Settings.
- **Start at login**, in Settings.

**Build:** on an Apple silicon Mac with macOS 13 or later, install Apple's command line tools (`xcode-select --install`), run `./build.sh`, then move `build.noindex/NightShield.app` to Applications.

**Made with AI:** the code, design and texts were written with AI tools, including Claude by Anthropic. The idea, the requests and the everyday testing are mine. I don't take credit for writing the code.

Detailed documentation is in Hebrew, in [docs](docs).

**Credit:** the colour temperature formula is based on [the algorithm published by Tanner Helland](https://tannerhelland.com/2012/09/18/convert-temperature-rgb-algorithm-code.html), from PhotoDemon, under a BSD license.

**License:** [MIT](LICENSE). The colour formula stays under [Tanner Helland's BSD license](THIRD-PARTY-NOTICES.md).

This is a personal project, provided as is, without warranty. Lid Closed changes a system sleep setting and asks for an administrator password once. That approval covers only turning it on and off, and can be removed in Settings. Don't put your Mac in a bag while it's on. The low-battery turn-off has been tested in simulation only.
