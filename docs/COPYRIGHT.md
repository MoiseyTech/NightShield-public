# זכויות יוצרים וקרדיטים

נבדק ב-1 בינואר 2027. זה סיכום של מה שנמצא, ולא ייעוץ משפטי.

## בקצרה
- הפרויקט ברישיון [MIT](../LICENSE).
- רכיב אחד מגיע מאדם אחר: נוסחת הצבע של Tanner Helland, ברישיון BSD. הקרדיט והרישיון המלא נמצאים ב-[THIRD-PARTY-NOTICES.md](../THIRD-PARTY-NOTICES.md).

## כל הרכיבים

| רכיב | מקור | תנאים | מצב |
|---|---|---|---|
| ספריות המערכת (SwiftUI, AppKit, Combine, Foundation, CoreGraphics, Carbon, IOKit) | Apple, חלק מ-macOS | הסכם Xcode ו-SDK של Apple | תקין. לא מועתקות לפרויקט |
| כלי שורת הפקודה (`pmset`, `ioreg`, `osascript`) | Apple, חלק מ-macOS | רישיון macOS | תקין. האפליקציה רק מפעילה אותם |
| סמלי SF Symbols בחלונות ובשורת התפריטים | Apple | סעיף 2.10 בהסכם: מותר באפליקציות למוצרי Apple, ואסור באייקון, בלוגו או כסימן מסחר | תקין. האייקון והלוגו לא משתמשים בהם |
| נוסחת הצבע ב-`KelvinColorMath` | Tanner Helland, מתוך PhotoDemon | BSD | תקין, עם קרדיט והרישיון המלא |
| האייקון והלוגו מגרסה 1.10.0 (שקיעה) | צוירו לפרויקט בקוד, ב-`SettingSun`, ב-`Horizon` וב-`make-icon.swift` | אין צד שלישי ידוע | תקין |
| קוד גרסה 1.2.0 | נכתב בעזרת AI. לא תועד באיזה כלי. לא נמצאו בו קרדיט או קישור למקור אחר | לא ידוע | לא נמצאה בעיה, אבל אי אפשר לשלול לגמרי קטע שדומה לקוד קיים |
| השינויים בגרסאות 1.3.0 עד 1.13.0 והתיעוד | נכתבו עם Claude של Anthropic | ראו בהמשך | תקין |

אין בפרויקט ספריות צד שלישי, גופנים מצורפים, צלילים או תמונות מהרשת.

## נוסחת הצבע
ארבעת המקדמים בקוד זהים למקדמים ש-[Tanner Helland פרסם](https://tannerhelland.com/2012/09/18/convert-temperature-rgb-algorithm-code.html), אחרי חלוקה ב-255. אותם מקדמים נמצאים גם [בקוד של PhotoDemon](https://github.com/tannerhelland/PhotoDemon/blob/91de2b57a42ac46c6f55955403842c242652b235/Forms/VBP_FormColorTemp.frm), התוכנה שלו, שפורסמה ברישיון BSD. הרישיון מתיר שימוש, שינוי והפצה, כל עוד מצרפים את הקרדיט ואת נוסח הרישיון. `build.sh` מצרף אותם גם לאפליקציה הבנויה.

המיזוג עם לבן, העמעום והרצפות הם תוספת של האפליקציה.

## קוד שנכתב בעזרת AI
לפי [תנאי השימוש לצרכנים של Anthropic](https://www.anthropic.com/legal/consumer-terms), החברה מעבירה למשתמש את הזכויות שלה בתוצרים, אם יש לה כאלה, בכפוף לעמידה בתנאים.

במדינות רבות עוד לא ברור עד כמה קוד שנוצר בעיקר על ידי AI מוגן בזכויות יוצרים. המשמעות המעשית היא שייתכן שיהיה קשה למנוע מאחרים להעתיק אותו. זה לא מפריע להשתמש בו.

## שמות
- **Night Shift** ו-**macOS** הם שמות של Apple. האפליקציה לא קשורה ל-Apple.
- **Caffeine** הוא גם שם של אפליקציה ותיקה למק. כאן הוא שם של מצב בתוך האפליקציה.
- **NightShield:** בחיפוש קצר ברשת לא נמצאה אפליקציה למק באותו שם. לא נעשתה בדיקת סימני מסחר.

## מקורות
- [Xcode and Apple SDKs Agreement, סעיף 2.10](https://www.apple.com/legal/sla/docs/xcode.pdf)
- [הקוד של PhotoDemon מ-2012](https://github.com/tannerhelland/PhotoDemon/blob/91de2b57a42ac46c6f55955403842c242652b235/Forms/VBP_FormColorTemp.frm)
- [How to Convert Temperature (K) to RGB, Tanner Helland](https://tannerhelland.com/2012/09/18/convert-temperature-rgb-algorithm-code.html)
- [Anthropic Consumer Terms](https://www.anthropic.com/legal/consumer-terms)
