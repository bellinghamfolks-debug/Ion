# تجهيز النشر في App Store

## قبل الرفع

- [ ] المراجعة الشرعية مكتملة و`reviewStatus: approved` (RELIGIOUS_REVIEW).
- [ ] تراخيص التلاوات محسومة أو أُزيل القرّاء غير المرخّصين (CONTENT_SOURCES).
- [ ] قاعدة القرآن مبنية ومشحونة، وخط أميري قرآن موجود.
- [ ] الاسم النهائي ومعرّف الحزمة في `Base.xcconfig`.
- [ ] اختبار على iPhone حقيقي وiPad وساعة: المواقيت، التنبيهات، القبلة، الويدجت، النشاط الحي، iCloud بين جهازين.
- [ ] خطة سهولة الوصول وخطة الأداء منفذتان.
- [ ] سياسة الخصوصية منشورة على رابط عام (PRIVACY_POLICY).
- [ ] إن كان الخادم منشورًا: `API_BASE_URL` و`CONTENT_PUBLIC_KEY` مضبوطان.

## App Store Connect

1. My Apps ‏> + ‏> New App: المنصات iOS، اللغة الأساسية العربية، المعرّف نفسه في Xcode.
2. **الفئة:** نمط الحياة (Lifestyle)، والثانوية: مرجع (Reference).
3. **التصنيف العمري:** 4+.
4. **التشفير:** `ITSAppUsesNonExemptEncryption = false` مضبوط في Info.plist (التطبيق يستخدم HTTPS والتوقيع فقط).
5. **سياسة الخصوصية:** رابط الصفحة المنشورة.
6. **App Privacy (ملصق الخصوصية):**
   كلها «غير مرتبطة بهوية» (Data Not Linked to You) وبلا تتبع:
   - Identifiers ‏> Device ID: المعرّف العشوائي ورمز الإشعارات.
   - Usage Data ‏> Product Interaction: عدد مرات استخدام الميزات.
   - Diagnostics ‏> Crash Data وPerformance Data وOther Diagnostic Data.
   - Location ‏> Coarse Location: رمز الدولة، وإحداثيات مقرّبة في تقرير التشخيص الذي يرسله المستخدم.
   - User Content ‏> Other User Content: أسئلة المساعد والبحث بالمعنى وسؤال الآية، والاسم المكتوب في المجموعات.
   هذا يطابق `PrivacyInfo.xcprivacy` المشحون.

## نص المتجر

### العربية

**الاسم (٣٠ حرفًا):** محراب: الصلاة والقرآن
**العنوان الفرعي (٣٠ حرفًا):** أذان وقبلة ومصحف وأذكار
**الكلمات المفتاحية (١٠٠ حرف):** صلاة,أذان,قبلة,قرآن,مصحف,أذكار,مسبحة,رمضان,هجري,زكاة,ختمة,حفظ,عمرة,حج,دعاء,تفسير,منبه

**الوصف:**

> محراب للصلاة والقرآن. أساسياته تعمل دون إنترنت، بلا إعلانات ولا حسابات.
>
> الصلاة: مواقيت دقيقة بطرق الهيئات المعتمدة، ومنبّه يرن حتى في الوضع الصامت، وقبلة بالبوصلة أو بالنغمة وحدها، ووضع للمسافر.
>
> القرآن: المصحف كاملًا مع التلاوة والتفسير والتراجم، والبحث بالمعنى لا بالحروف، والتسميع بصوتك، ومراجعة الحفظ، والتعرف على صفحة مصحفك المطبوع بالكاميرا.
>
> العبادات: أذكار وأدعية بمصادرها، ومسبحة تعدّ بصوتك، ودليل العمرة والحج مع عدّاد الطواف والسعي، ورمضان والعشر الأواخر والعيد والزكاة.
>
> معًا: ختمة جماعية ومجموعة للعائلة برمز بلا تسجيل، وركن للأطفال، ووضع مبسّط لكبار السن.
>
> صُمم ليستخدمه المكفوف كاملًا دون مساعدة. متاح بالعربية والإنجليزية والأردية والإندونيسية والتركية والبنغالية والفارسية.

### English

**Name:** Mihrab: Prayer & Quran
**Subtitle:** Adhan, Qibla, mushaf, adhkar
**Keywords:** prayer,adhan,qibla,quran,adhkar,tasbeeh,ramadan,hijri,zakat,khatma,hifz,umrah,hajj,dua,athan,salah

**Description:**

> Mihrab is for prayer and the Quran. Its essentials work offline, with no ads and no accounts.
>
> Prayer: accurate times by the recognised methods, an alarm that rings even in Silent mode, the Qibla by compass or by sound alone, and a mode for travellers.
>
> Quran: the whole mushaf with recitation, tafsir and translations; search by meaning, not letters; recite from memory and have missing words found; spaced review; point the camera at a printed page to hear it.
>
> Worship: adhkar and duas with their sources, a misbaha that counts your voice, step-by-step umrah and hajj with tawaf and sa'i counters, Ramadan, the last ten nights, Eid and zakat.
>
> Together: a group khatma or family group with a code and no sign-up, a children's corner, and a simple mode for seniors.
>
> Built so that a blind person can use all of it unaided. In Arabic, English, Urdu, Indonesian, Turkish, Bengali and Persian.

### ما الجديد في هذا الإصدار

> تصميم جديد كامل بعمارة وبلاط. رمضان: منبّهات السحور والإمساك والإفطار، وختمة تعيد توزيع ما فاتك. البحث بالمعنى، والتسميع، والتعرف على صفحة المصحف. دليل الحج والعمرة. الأوامر الصوتية. الختمة الجماعية.

## لقطات الشاشة

المقاسات المطلوبة حاليًا: iPhone 6.9 بوصة (1320×2868)، وiPad 13 بوصة (2064×2752)، وApple Watch. خذها من المحاكي بالعربية والإنجليزية: الرئيسية، المواقيت، القبلة، المصحف، الأذكار، رمضان، الويدجت، الساعة.

## ملاحظات للمراجعين (App Review Notes)

> The core of the app works offline. Location is used on the device for prayer times and the Qibla, and with Apple's place lookup to name the city; a city can be picked by hand. No account is required.
>
> Microphone and speech recognition: More > Talk to Mihrab, the misbaha, the tawaf counter, and "Recite from memory" in the Quran reader. Nothing is recorded. Camera: Quran tab > menu > Recognise a mushaf page; a photo can be used instead.
>
> Group khatma: Worship > Group khatma. Members type a first name and join by an 8-letter code; names with links or phone numbers are refused, the creator can remove members, and there is no messaging between users.
>
> Help for every feature: More > Help.
>
> Generated text appears only in the assistant and "Ask about the ayah", is labelled as generated, and never supplies scripture: verses come from the text stored in the app. Quran text: Tanzil.net (CC BY 3.0). Hadiths: HadeethEnc.com.

## بعد الرفع

1. Archive من Xcode ‏> Distribute App ‏> App Store Connect.
2. TestFlight: وزّعه على مختبرين داخليين ثم خارجيين لأسبوع على الأقل.
3. أرسله للمراجعة.
