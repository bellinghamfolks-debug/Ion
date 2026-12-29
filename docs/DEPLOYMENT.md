# نشر الخادم البديل ولوحة الإدارة

التطبيق متصل اليوم بخادم حي منشور (انظر ARCHITECTURE). هذا الدليل لمن يريد نشر الخادم البديل في `backend/` على Cloudflare، ولا يقدّم الميزات المذكورة في API بأنها للخادم الحي وحده.

الخادم اختياري: التطبيق يعمل كاملًا بدونه. انشره إن أردت تحديث المحتوى دون إصدار جديد، أو الإعلانات، أو الميزات البعيدة، أو المساعد.

كل الأوامر من مجلد `backend/`. تحتاج حساب Cloudflare (خطة Workers المدفوعة 5 دولارات شهريًا لأن الملفات قد تتجاوز حدود الخطة المجانية، انظر COSTS) وNode 22.

## 1. التثبيت والدخول

```bash
cd backend
npm install
npx wrangler login
```

## 2. إنشاء الموارد

```bash
npx wrangler d1 create mihrab              # انسخ database_id إلى wrangler.toml
npx wrangler r2 bucket create mihrab-content
npx wrangler kv namespace create CACHE      # انسخ id إلى wrangler.toml
npm run migrate:remote
```

## 3. الإعدادات والأسرار

في `wrangler.toml` عدّل `PUBLIC_BASE_URL` (عنوان الخادم العام) و`ACCESS_TEAM_DOMAIN` و`ACCESS_AUD` (الخطوة 5).

```bash
npm run keys                                     # يطبع المفتاحين؛ لا يحفظ شيئًا على القرص
npx wrangler secret put CONTENT_SIGNING_KEY      # الصق المفتاح الخاص
npx wrangler secret put IP_HASH_SALT             # نص عشوائي طويل، مثل ناتج: openssl rand -hex 32
```

ضع المفتاح العام في `ios/Config/Base.xcconfig` في `CONTENT_PUBLIC_KEY`. لا تشارك المفتاح الخاص ولا تضعه في git.

## 4. النشر

```bash
npx wrangler deploy
curl https://<عنوانك>/health     # {"ok":true}
```

لاستخدام نطاقك الخاص، أضف مسارًا مخصصًا من لوحة Cloudflare ‏> Workers ‏> Settings ‏> Domains.

## 5. حماية لوحة الإدارة بـ Cloudflare Access

1. Zero Trust ‏> Access ‏> Applications ‏> Add ‏> Self-hosted.
2. النطاق: `<عنوانك>/admin` (يشمل `/admin/api`).
3. السياسة: Allow للبريد الإلكتروني للمشرفين فقط، مع رمز يُرسل للبريد أو مزوّد هوية.
4. من صفحة التطبيق انسخ **Application Audience (AUD) Tag** إلى `ACCESS_AUD`، واسم الفريق إلى `ACCESS_TEAM_DOMAIN`، ثم أعد النشر.

يتحقق الخادم بنفسه من توقيع رمز Access وجمهوره وصلاحيته، فلا يكفي تجاوز Access للدخول.

## 6. أول مالك

```bash
npx wrangler d1 execute mihrab --remote --command \
  "INSERT INTO admin_users (email, display_name, role, created_at, created_by) VALUES ('بريدك', 'اسمك', 'owner', strftime('%Y-%m-%dT%H:%M:%SZ','now'), 'setup')"
```

ثم افتح `<عنوانك>/admin` وأضف بقية المشرفين من تبويب المشرفين. لكي يعمل سير المراجعة تحتاج شخصين على الأقل: من يرفع ومن يراجع.

## 7. رفع قاعدة القرآن للتحديثات

1. ابنِ القاعدة (`python3 content/build_content.py`).
2. في اللوحة: المحتوى ‏> إضافة عنصر بالمفتاح `quran.sqlite` والنوع «قاعدة بيانات SQLite».
3. ارفع `content/dist/quran.sqlite` وضع رقم النسخة من `content/dist/manifest-item.json`.
4. أرسلها للمراجعة، ويعتمدها شخص آخر، ثم انشرها.

مفاتيح العناصر التي يعرفها التطبيق: `quran.sqlite`، `adhkar.json`، `duas.json`، `daily_ayat.json`، `reciters.json`، وملفات الأصوات (النوع «صوت»).

## 8. المساعد (اختياري)

```bash
python3 tools/seed_reference.py ../content/dist/quran.sqlite dist/seed
npx wrangler d1 execute mihrab --remote --file dist/seed/01_ayah.sql
npx wrangler d1 execute mihrab --remote --file dist/seed/02_hadith.sql
npx wrangler d1 execute mihrab --remote --file dist/seed/03_fts.sql
npx wrangler secret put ANTHROPIC_API_KEY
```

ثم اضبط `AI_MODEL` في `wrangler.toml` باسم النموذج الذي يتيحه حسابك (لا قيمة افتراضية عن قصد)، وأعد النشر، وفعّل ميزة `assistant` من اللوحة، ويمكن البدء بنسبة إطلاق صغيرة. تكلفة كل سؤال تقع على حساب مزوّد الذكاء الاصطناعي.

## 9. المراقبة

- السجلات المباشرة: `npx wrangler tail`.
- تقارير الأعطال من الأجهزة: تبويب التشخيص في اللوحة.
- الاستخدام: تبويب الاستخدام (عدادات يومية مجمّعة).
- يمكنك تفعيل Workers Logs من لوحة Cloudflare للاحتفاظ بالسجلات.

## 10. النسخ الاحتياطي والتراجع

- D1 يحتفظ بنقاط استرجاع لمدة 30 يومًا (Time Travel): `npx wrangler d1 time-travel restore mihrab --timestamp <وقت>`.
- للتراجع عن محتوى: انشر النسخة السابقة من جديد (ارفعها نسخةً أحدث رقمًا)، لأن التطبيق لا يقبل رقم نسخة أقل.
- للتراجع عن الشيفرة: `npx wrangler rollback`.
