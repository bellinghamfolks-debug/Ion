# قواعد البيانات

يحتوي المشروع على ثلاث قواعد بيانات منفصلة.

## 1. قاعدة المحتوى `quran.sqlite` (على الجهاز، للقراءة فقط)

تبنيها `content/build_content.py`، ويُشحن بها التطبيق، وتُحدَّث بالبيان الموقّع.

| الجدول | الأعمدة | ملاحظات |
|---|---|---|
| `surah` | `id, name_ar, name_en, name_translation, ayah_count, revelation, first_page` | 114 سطرًا |
| `ayah` | `id, surah, number, text_uthmani, text_simple, text_normalized, juz, page, hizb_quarter, sajda` | 6236 سطرًا. `sajda`: ‏0 لا، 1 مستحبة، 2 واجبة بحسب بيانات تنزيل. فهارس على `page` و`juz` |
| `ayah_fts` | `text_normalized` | FTS5 بمحتوى خارجي من `ayah`؛ البحث بلا تشكيل ولا همزات ولا تاء مربوطة |
| `juz` | `id, surah, ayah` | بداية كل جزء |
| `hadith` | `id, language, title, text, attribution, grade, explanation` | من موسوعة الأحاديث، بلغات متعددة |
| `sources` | `key, name, version, license, url, retrieved_at` | تظهر في صفحة المصادر داخل التطبيق |
| `meta` | `key, value` | `content_version` و`built_at` وإشعار تنزيل والأعداد |

قاعدة التطبيع (يجب أن تبقى متطابقة في ثلاثة أماكن: `PrayerKit/Text/ArabicNormalizer.swift` و`content/build_content.py` و`backend/src/lib/arabic.ts`): حذف التشكيل وعلامات المصحف والتطويل، وتوحيد الألف (أ إ آ ٱ ← ا)، والياء (ى ← ي)، والتاء المربوطة (ة ← ه)، والهمزات على الواو والياء.

**الترقية:** كل نسخة قاعدة كاملة جديدة برقم `content_version` أكبر. يستبدل التطبيق الملف كله بعد التحقق، فلا حاجة لهجرات على الجهاز.

## 2. بيانات المستخدم (SwiftData، على الجهاز وiCloud)

نماذج في `ios/Mihrab/Models/WorshipModels.swift`: `PrayerLog`، `VoluntaryLog`، `FastLog`، `QuranSession`، `QuranBookmark`، `ReadingHistory`، `KhatmaPlan`، `DhikrLog`، `DhikrGoal`، `RoutineLog`، `HifzItem`.

قواعد CloudKit متّبعة: كل الخصائص اختيارية أو لها قيم افتراضية، ولا قيود تفرّد، والعلاقات اختيارية. إذا لم يكن iCloud متاحًا تُحفظ محليًا فقط.

**الهجرات:** إضافة خاصية اختيارية أو بقيمة افتراضية لا تحتاج هجرة. أي تغيير آخر (إعادة تسمية، حذف، تغيير نوع) يحتاج `VersionedSchema` و`SchemaMigrationPlan`، مع العلم أن CloudKit لا يقبل حذف الحقول من مخطط الإنتاج بعد نشره، فاحرص على الإضافة فقط.

الإعدادات الخفيفة (طريقة الحساب، الموقع المحفوظ، خيارات التنبيه) في `UserDefaults` الخاص بمجموعة التطبيقات لتقرأها الويدجت والساعة.

## 3. قاعدة الخادم البديل (Cloudflare D1)، غير منشور

الخادم الحي يستعمل Firestore، ومجموعاته في `DEVELOPER_DATA.md`.

الهجرات في `backend/migrations/` وتُطبَّق بـ `npm run migrate:remote`. الجداول:

| الجدول | الغرض |
|---|---|
| `admin_users` | المشرفون وأدوارهم |
| `content_items`, `content_versions` | عناصر المحتوى ونسخها وحالة مراجعتها، والملفات نفسها في R2 |
| `manifests` | كل بيان موقّع |
| `flags`, `config_values`, `config_meta` | الإعدادات البعيدة ونسختها وأقل نسخة مدعومة |
| `announcements` | الإعلانات |
| `audit_log` | سجل كل تغيير إداري |
| `diagnostics` | تقارير اختيارية، تُحذف بعد 90 يومًا |
| `usage_daily` | عدادات يومية مجمّعة بلا معرّفات |
| `rate_limits` | نوافذ حدود الاستخدام، تُحذف بعد يومين |
| `assistant_tokens` | رموز المساعد مخزّنة كبصمة SHA-256 |
| `ref_ayah`, `ref_ayah_fts`, `ref_hadith` | النصوص المرجعية للتحقق من اقتباسات المساعد |

**إضافة هجرة:** أنشئ `backend/migrations/0002_وصف.sql`، واختبرها محليًا بـ `npm run migrate:local`، ثم `npm run migrate:remote`. اختبارات الخادم تطبّق كل الهجرات بالترتيب على SQLite حقيقية، فشغّل `npm test` بعد كل هجرة.
