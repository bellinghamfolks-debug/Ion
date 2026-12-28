# محراب (Mihrab)

تطبيق صلاة إسلامي متكامل للآيفون والآيباد وساعة أبل، مع خادم محتوى ولوحة إدارة.

- **التطبيق** (`ios/`): SwiftUI لنظام iOS 17 وما بعده، خمس تبويبات (الرئيسية، الصلاة، القرآن، العبادات، المزيد)، مواقيت الصلاة بحساب محلي، الأذان والتنبيهات، القبلة، المصحف كاملًا مع البحث والتلاوة والتفسير والترجمات، الأذكار والأدعية والمتابعة، رمضان، التقويم الهجري، الزكاة، الويدجت والأنشطة الحية وSiri والساعة، ومزامنة iCloud. يعمل دون إنترنت بعد التثبيت.
- **الخادم** (`backend/`): Cloudflare Workers + D1 + R2 + KV. الإعدادات البعيدة والميزات، الإعلانات، بيان محتوى موقّع بـ Ed25519، تقارير التشخيص، عدادات استخدام بلا معرّفات، ومساعد اختياري لا يعرض إلا اقتباسات تحقق منها الخادم.
- **لوحة الإدارة** (`admin/`): عربية، بصلاحيات (مالك، محرر، مراجع، مطّلع)، مراجعة إلزامية من شخص ثانٍ قبل النشر، وسجل تدقيق لكل تغيير.
- **المحتوى** (`content/`): أداة تبني قاعدة القرآن من نص تنزيل الموثّق، والأحاديث من موسوعة الأحاديث (HadeethEnc)، وخط أميري قرآن، وتتحقق من كل آية قبل القبول.

ابدأ من **[docs/STATUS.md](docs/STATUS.md)** لمعرفة ما اكتمل وما يلزمك على جهاز ماك، ثم **[docs/BUILDING.md](docs/BUILDING.md)**.

| المستند | المحتوى |
|---|---|
| [STATUS](docs/STATUS.md) | ما اكتمل، وما لم يُختبر بعد، وما يلزمك |
| [BUILDING](docs/BUILDING.md) | بناء التطبيق على ماك خطوة بخطوة |
| [ARCHITECTURE](docs/ARCHITECTURE.md) | بنية التطبيق والخادم وتدفق البيانات |
| [DATABASE](docs/DATABASE.md) | مخطط قاعدة المحتوى وقاعدة الخادم والهجرات |
| [API](docs/API.md) و[openapi.yaml](backend/openapi.yaml) | واجهات الخادم العامة والإدارية |
| [DEPLOYMENT](docs/DEPLOYMENT.md) | نشر الخادم ولوحة الإدارة على Cloudflare |
| [CONTENT_SOURCES](docs/CONTENT_SOURCES.md) | مصادر المحتوى وتراخيصها |
| [RELIGIOUS_REVIEW](docs/RELIGIOUS_REVIEW.md) | خطوات المراجعة الشرعية قبل الإطلاق |
| [DESIGN_SYSTEM](docs/DESIGN_SYSTEM.md) | الألوان والخطوط والمكونات |
| [APP_STORE](docs/APP_STORE.md) | تجهيز النشر في App Store |
| [PRIVACY_POLICY](docs/PRIVACY_POLICY.md) | سياسة الخصوصية بالعربية والإنجليزية (تُبنى من `content/data/legal`) |
| [TERMS_OF_USE](docs/TERMS_OF_USE.md) | شروط الاستخدام بالعربية والإنجليزية (تُبنى من `content/data/legal`) |
| [ACCESSIBILITY_TEST_PLAN](docs/ACCESSIBILITY_TEST_PLAN.md) | خطة اختبار سهولة الوصول |
| [PERFORMANCE_TEST_PLAN](docs/PERFORMANCE_TEST_PLAN.md) | خطة اختبار الأداء |
| [COSTS](docs/COSTS.md) | تقدير التكاليف الشهرية |

## الترخيص

الشيفرة ملكك. المحتوى الديني له تراخيص أصحابه، وهي مذكورة في [CONTENT_SOURCES](docs/CONTENT_SOURCES.md) وتظهر داخل التطبيق في صفحة المصادر.
