# بناء التطبيق على ماك

الوقت المتوقع لأول بناء: ساعة تقريبًا، أغلبها تنزيل الأدوات.

## 1. المتطلبات

- macOS 14 أو أحدث، و**Xcode 16** أو أحدث (من App Store).
- حساب **Apple Developer** (لتشغيل التطبيق على جهاز حقيقي، وiCloud، والأنشطة الحية، والنشر).
- [Homebrew](https://brew.sh)، ثم:

```bash
brew install xcodegen python@3.12
```

## 2. إعداد المعرّفات

افتح `ios/Config/Base.xcconfig` وعبّئ:

- `DEVELOPMENT_TEAM`: معرّف فريقك (10 أحرف) من Xcode ‏> Settings ‏> Accounts.
- `BUNDLE_ID_PREFIX`: بادئة تملكها، مثل `com.example`. منها تُشتق معرّفات التطبيق ومجموعة التطبيقات وحاوية iCloud تلقائيًا.
- `API_BASE_URL`: عنوان الخادم بعد نشره، أو اتركه كما هو ليعمل التطبيق دون خادم.
- `CONTENT_PUBLIC_KEY`: المفتاح العام لتوقيع المحتوى (الخطوة 6). يمكن تركه فارغًا إلى أن تنشر الخادم؛ عندها لا يقبل التطبيق أي تحديث محتوى من الشبكة.

## 3. بناء محتوى القرآن والخط

من جذر المشروع:

```bash
python3 content/build_content.py
```

تنزّل الأداة نص المصحف (الرسم العثماني والإملائي) وبيانات الأجزاء والصفحات من **تنزيل**، وعيّنة من الأحاديث المترجمة من **موسوعة الأحاديث (HadeethEnc)**، وخط **أميري قرآن**. تتحقق من أن عدد السور 114 والآيات 6236 وأن النصين متطابقان مع بيانات تنزيل، ثم تكتب:

- `ios/Mihrab/Resources/Content/quran.sqlite` (يُشحن مع التطبيق)
- `ios/Mihrab/Resources/Fonts/AmiriQuran.ttf` و`OFL.txt`
- `content/dist/quran.sqlite` و`manifest-item.json` (لرفعها من لوحة الإدارة لاحقًا)

خيارات مفيدة: `--hadith-limit 400`، `--hadith-languages ar,en`، `--skip-font`، `--content-version 2026121101`. شغّل `python3 content/build_content.py --help` للقائمة.

إذا لم تتوفر قاعدة القرآن، يعمل التطبيق ويعرض في تبويب القرآن رسالة بأن المحتوى غير مثبّت ويحاول تنزيله من الخادم.

## 4. توليد الأصول والنصوص

```bash
cd ios
python3 Scripts/assets/make_assets.py      # الأيقونة والألوان ونغمة التنبيه (موجودة مسبقًا، أعد توليدها إن غيّرت التصميم)
python3 Scripts/generate_strings.py         # Localizable.strings من Scripts/l10n/*.tsv
python3 Scripts/check_localization.py .     # يتأكد أن كل مفتاح مستخدم موجود بالعربية والإنجليزية
```

## 5. إنشاء مشروع Xcode وتشغيله

```bash
cd ios
xcodegen generate
open Mihrab.xcodeproj
```

في Xcode:

1. اختر هدف **Mihrab** وجهازك أو محاكي iPhone.
2. في **Signing & Capabilities** تأكد أن الفريق صحيح لكل هدف (Mihrab، MihrabWidgets، MihrabWatch، MihrabWatchWidgets). يُنشئ Xcode معرّفات التطبيقات ومجموعة التطبيقات وحاوية iCloud تلقائيًا عند تفعيل «Automatically manage signing».
3. اضغط Run.

يُبنى المشروع ويُختبر آليًا عند كل دفع (`.github/workflows/ci.yml`)، ونسخة غير موقّعة من التطبيق تُنشر في الفرع `mihrab-ipa`.

## 6. الاختبارات

```bash
# اختبارات الحزمة الحسابية (بلا محاكي)
cd ios/Packages/PrayerKit && swift test

# اختبارات التطبيق وواجهته
cd ios && xcodebuild test -project Mihrab.xcodeproj -scheme Mihrab \
  -destination 'platform=iOS Simulator,name=iPhone 16'

# اختبارات أداة المحتوى
python3 -m unittest discover -s content/tests

# اختبارات الخادم (Node 22.6 أو أحدث، دون تثبيت أي حزمة)
cd backend && npm test
```

## 7. التشغيل مع الخادم (اختياري)

1. انشر الخادم كما في `DEPLOYMENT.md`.
2. ولّد مفتاح التوقيع: `cd backend && npm run keys`. ضع المفتاح الخاص سرًّا في Cloudflare، والعام في `CONTENT_PUBLIC_KEY`.
3. ضع عنوان الخادم في `API_BASE_URL`، ثم أعد `xcodegen generate`.

## 8. مشاكل شائعة

| المشكلة | الحل |
|---|---|
| `No profiles for ... were found` | فعّل Automatically manage signing واختر فريقك في كل هدف. |
| iCloud لا يزامن في المحاكي | سجّل الدخول بحساب iCloud في إعدادات المحاكي، أو جرّب على جهاز حقيقي. |
| البوصلة لا تعمل في المحاكي | طبيعي؛ اختبر القبلة على جهاز حقيقي. |
| خط المصحف يظهر بخط النظام | لم يُنزّل خط أميري قرآن؛ أعد الخطوة 3 دون `--skip-font`. |
| رسالة «المحتوى غير مثبّت» في تبويب القرآن | لم تُبنَ `quran.sqlite`؛ أعد الخطوة 3 ثم `xcodegen generate`. |
