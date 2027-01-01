import Foundation

/// The legal documents as text. One paragraph per rule, in Arabic and English, and the Arabic prevails.
/// Every period and every claim here is what the server and the app do; change them together.
struct LegalSection: Identifiable {
    let title: String
    let paragraphs: [String]
    var id: String { title }

    init(_ ar: String, _ en: String, _ paragraphs: [(String, String)]) {
        title = LE(ar, en)
        self.paragraphs = paragraphs.map { LE($0.0, $0.1) }
    }
}

enum LegalDocuments {
    static var updated: String { LE("تاريخ السريان: 31 ديسمبر 2026. الإصدار 3.8.", "Effective date: 31 December 2026. Version 3.8.") }
    private static let contact = "ubdallahalrashdee@gmail.com"

    // MARK: - Privacy

    static var privacyIntro: String {
        LE("تبيّن هذه السياسة البيانات الشخصية التي يعالجها تطبيق EnglishNova وخدماته، وأغراض معالجتها، والجهات التي تتلقاها، ومدد الاحتفاظ بها، وحقوق صاحبها وكيفية ممارستها.",
           "This policy sets out the personal data processed by the EnglishNova app and its services, the purposes of processing, the recipients, the retention periods, and the rights of the data subject and how to exercise them.")
    }

    static var privacy: [LegalSection] { [
        LegalSection("1. جهة التحكم ونطاق السياسة", "1. Controller and scope", [
            ("جهة التحكم في البيانات الشخصية هي مشغّل تطبيق EnglishNova، ومقره المملكة العربية السعودية. ويُقصد بـ«نحن» المشغّل، وبـ«المستخدم» كل من يستخدم التطبيق.",
             "The controller of personal data is the operator of the EnglishNova app, based in the Kingdom of Saudi Arabia. “We” means the operator, and “the user” means any person using the app."),
            ("تسري هذه السياسة على التطبيق وأداة الشاشة الرئيسية والخدمات المتصلة به. ولا تسري على مواقع الأطراف الأخرى وخدماتها.",
             "This policy applies to the app, its widget and the services connected to it. It does not apply to the sites and services of other parties."),
            ("يمكن استعمال الدروس والمراجعة والخطة اليومية دون حساب. وتبقى بيانات التعلّم في هذه الحالة على جهاز المستخدم.",
             "Lessons, review and the daily plan can be used without an account. In that case, learning data remains on the user's device.")
        ]),
        LegalSection("2. البيانات التي نعالجها", "2. Data we process", [
            ("بيانات الحساب: البريد الإلكتروني، واسم العرض، ومعرّف الحساب، وطريقة تسجيل الدخول. وتُحفظ كلمة المرور بصيغة تجزئة غير قابلة للقراءة. وعند تسجيل الدخول باستخدام Google نتلقى رمز الهوية اللازم للتحقق، ولا نتلقى كلمة مرور ذلك الحساب.",
             "Account data: email address, display name, account identifier and sign-in method. Passwords are stored as an unreadable hash. When signing in with Google, we receive the identity token needed for verification and do not receive that account's password."),
            ("بيانات التعلّم المتزامنة: الدروس والنتائج والنقاط والمفردات والمراجعات والإعدادات، والإجابات الخاطئة وصوابها، ونتائج النطق، وخطة اليوم وما أُنجز منها أو تُخطي ومدته التقريبية.",
             "Synchronised learning data: lessons, results, points, vocabulary, reviews and settings; wrong answers and their corrections; pronunciation results; and the day's plan, what was completed or skipped of it and approximately how long it took."),
            ("مدخلات الخدمات المتصلة: ما يكتبه المستخدم أو يقوله أو يستورده عند طلب خدمة تعتمد على الخادم، وما يخبر به «مدرّبك».",
             "Inputs to connected services: what the user writes, says or imports when requesting a service that relies on the server, and what the user tells “Your coach”."),
            ("بيانات المجموعات والدوري والشهادات: اسم العرض ونقاط الأسبوع والمركز، والاسم المدوّن في الشهادة ومستواها وتاريخها ومعدلها.",
             "Group, league and certificate data: display name, weekly points and rank; and the name entered on a certificate with its level, date and average."),
            ("بيانات التشغيل: نوع العملية ووقتها وحجمها وحالتها، وعدد وحدات الذكاء الاصطناعي المستخدمة في اليوم، ومدة المكالمة ومقدار الصوت المتبادل فيها. وتمر بيانات الاتصال، مثل عنوان الشبكة، عبر البنية المستضيفة.",
             "Operational data: the type, time, size and status of an operation; the number of AI units used in a day; and the length of a call and the amount of audio exchanged. Connection data such as the network address passes through the hosting infrastructure."),
            ("تقارير التشخيص: تُرسل بطلب المستخدم، أو تلقائيًا إذا فعّل ذلك. وهي تصف الشاشات ومدد التحميل والأعطال، ولا تتضمن الإجابات أو الكلام أو كلمة المرور.",
             "Diagnostic reports: sent at the user's request, or automatically if the user enables this. They describe screens, loading times and faults, and do not include answers, speech or passwords."),
            ("سجل قرارات الخطة: سجل يومي يبيّن الخطوات التي اختارها النظام وسبب اختيارها ومدتها ونتيجتها، وتقديراته لما يعرفه المستخدم. ولا يتضمن نص الإجابات أو الكلام أو الاسم.",
             "Plan decision log: a daily record of the steps the system chose, the reason for each, its duration and result, and the system's estimates of what the user knows. It does not include the text of answers, speech or the name."),
            ("إحصاء الأسئلة: لا يُرسل إلا بموافقة المستخدم، ويقتصر على عدد الإجابات الصحيحة والخاطئة لكل سؤال دون هوية.",
             "Question statistics: sent only with the user's consent, and limited to the number of right and wrong answers for each question without identity.")
        ]),
        LegalSection("3. معالجة الصوت والصور والنصوص المستوردة", "3. Voice, images and imported texts", [
            ("المكالمة المباشرة: يُنقل صوت المستخدم إلى الخادم ثم إلى جهة المعالجة لحظة بلحظة لإنتاج الرد. ولا يُحفظ التسجيل الصوتي. وتُحفظ ملاحظات قصيرة وأخطاء وملخص للمكالمة إذا كان الخياران المخصصان لذلك مفعّلين.",
             "Live calls: the user's voice is transmitted to the server and then to the processor in real time in order to produce a reply. The audio recording is not stored. Short notes, mistakes and a summary of the call are stored if the corresponding options are enabled."),
            ("تقييم النطق والطلاقة: يُرسل التسجيل القصير عند طلب التقييم، ويُحلَّل ثم لا يُحفظ على الخادم. وتُحفظ النتيجة والكلمات المستحقة للتدريب ضمن بيانات التعلّم.",
             "Pronunciation and fluency assessment: the short recording is sent when an assessment is requested, analysed, and then not stored on the server. The result and the words to be practised are stored with the learning data."),
            ("التعرّف على الكلام داخل الدروس: تنفّذه خدمة نظام iOS وفق إعدادات الجهاز وسياسة Apple، ولا يصل تسجيله إلى خوادمنا.",
             "Speech recognition inside lessons: performed by the iOS service according to the device's settings and Apple's policy. The recording does not reach our servers."),
            ("الصور: يُقرأ النص من الصورة على الجهاز، ولا تُرفع الصورة. ويُرسل النص الذي يؤكده المستخدم وحده.",
             "Images: text is read from the image on the device and the image is not uploaded. Only the text confirmed by the user is sent."),
            ("الملفات والنصوص المستوردة: يُستخرج النص على الجهاز، ثم يُرسل إلى الخادم لإعداد الدرس ولا يُحفظ فيه، ويُحفظ الدرس الناتج على الجهاز.",
             "Imported files and texts: the text is extracted on the device, then sent to the server to prepare the lesson and not stored there; the resulting lesson is stored on the device."),
            ("الأصوات الطبيعية: عند تشغيل جملة بالصوت الطبيعي يُرسل نصها إلى الخادم، ويُحفظ المقطع الصوتي الناتج لإعادة استخدامه دون ربطه بحساب. ويشمل ذلك جمل النصوص المستوردة إذا شُغّلت بهذا الصوت.",
             "Natural voices: when a sentence is played with a natural voice, its text is sent to the server and the resulting audio clip is stored for reuse without being linked to an account. This includes sentences of imported texts when they are played with that voice.")
        ]),
        LegalSection("4. التخصيص و«مدرّبك»", "4. Personalisation and “Your coach”", [
            ("إذا كان خيار «التخصيص من تقدّمي» مفعّلًا، يحلل النظام بيانات التعلّم المتزامنة، وملاحظات المكالمات، وما طلب المستخدم شرحه، وما أخبر به مدرّبه، لاستخلاص أسباب الأخطاء واقتراح الأنشطة والمستوى وإعداد التدريبات.",
             "If “Personalise from my progress” is enabled, the system analyses synchronised learning data, call notes, what the user asked to have explained, and what the user told the coach, in order to identify the causes of mistakes, suggest activities and a level, and prepare practice."),
            ("هذه النتائج، ومنها تقدير الإتقان والمستوى المثبت وتوقع المواعيد القادمة، آلية وذات غرض تعليمي، وقد تكون غير دقيقة. ولا يترتب عليها قرار يمس حقوق المستخدم أو أهليته.",
             "These results, including the estimates of mastery, the proven level and forecast dates, are automated, serve an educational purpose and may be inaccurate. They do not produce any decision affecting the user's rights or eligibility."),
            ("للمستخدم أن يطّلع على هذه النتائج في صفحة «مدرّبك»، وأن يحذف ما ذكره فيها، وأن يوقف التخصيص من «الإعدادات ثم الخصوصية». ويترتب على إيقافه حذف ما استُخلص وسجل قرارات الخطة، ويستمر التطبيق في العمل بقواعد عامة.",
             "The user may view these results on the Your coach page, delete what the user stated there, and disable personalisation in Settings › Privacy. Disabling it deletes what was concluded and the plan decision log, and the app continues to work under general rules.")
        ]),
        LegalSection("5. أغراض المعالجة وأسسها النظامية", "5. Purposes and legal bases", [
            ("تُعالج بيانات الحساب والتعلّم ومدخلات الخدمات لتقديم الخدمة التي يطلبها المستخدم، ومنها حفظ تقدّمه واستعادته على أجهزته وتصحيح إجاباته.",
             "Account data, learning data and service inputs are processed to provide the service the user requests, including storing progress, restoring it on the user's devices and correcting answers."),
            ("يستند التخصيص، وإحصاء الأسئلة، والإرسال التلقائي للتشخيص، وحفظ ذاكرة المكالمات إلى اختيار المستخدم، وله العدول عنه في أي وقت.",
             "Personalisation, question statistics, automatic diagnostics and call memory rest on the user's choice, which may be withdrawn at any time."),
            ("يُستخدم سجل قرارات الخطة لتخصيص الأيام، ولاكتشاف أخطاء النظام وإصلاحه وقياس أثر تحسينه.",
             "The plan decision log is used to personalise the days, to find and repair faults in the system, and to measure the effect of improvements."),
            ("تُعالج بيانات التشغيل لحماية الخدمة من إساءة الاستخدام، وتشخيص الأعطال، وضبط التكلفة، وفي حدود الالتزامات النظامية.",
             "Operational data is processed to protect the service from abuse, diagnose faults, control cost, and within the limits of legal obligations.")
        ]),
        LegalSection("6. الجهات التي تتلقى البيانات", "6. Recipients", [
            ("مزودو الاستضافة والبنية السحابية: لتشغيل الخدمة وحفظ بيانات الحساب والتعلّم.",
             "Hosting and cloud infrastructure providers: to operate the service and store account and learning data."),
            ("مزودو خدمات الذكاء الاصطناعي: لمعالجة النصوص والأصوات اللازمة للخدمة المطلوبة. ولا يُرسل إليهم البريد الإلكتروني أو كلمة المرور.",
             "AI service providers: to process the texts and audio needed for the requested service. The email address and password are not sent to them."),
            ("Apple: لوظائف النظام، ومنها التعرّف على الكلام. وGoogle: للتحقق من الهوية إذا اختار المستخدم تسجيل الدخول بها.",
             "Apple: for system functions, including speech recognition. Google: for identity verification if the user chooses to sign in with it."),
            ("المستخدمون الآخرون: يرى أعضاء المجموعة أو الدوري اسم العرض ونقاط الأسبوع والمركز. ويرى من يحوز رمز الشهادة بياناتها.",
             "Other users: members of a group or league see the display name, weekly points and rank. A person holding a certificate's code sees its details."),
            ("قد يلزم الإفصاح لجهة مختصة استنادًا إلى سند نظامي. ولا نبيع البيانات الشخصية ولا نؤجرها ولا نستخدمها في الإعلانات.",
             "Disclosure to a competent authority may be required on a legal basis. We do not sell or rent personal data or use it for advertising.")
        ]),
        LegalSection("7. الذكاء الاصطناعي والتدريب", "7. AI and training", [
            ("لا نستخدم بيانات المستخدمين لتدريب نماذج خاصة بنا، ولا نفعّل مشاركتها لتدريب نماذج المزوّد. وتُعالج المدخلات لدى خدمة مدفوعة تقيّد شروطها استخدام بيانات العميل في التدريب.",
             "We do not use users' data to train our own models and do not enable sharing it to train the provider's models. Inputs are processed by a paid service whose terms restrict using customer data for training."),
            ("قد يجري المزوّد معالجة وتسجيلًا محدودين لأغراض الأمان ومنع الإساءة وفق الشروط المنطبقة عليه.",
             "The provider may perform limited processing and logging for security and abuse prevention under the terms that apply to it.")
        ]),
        LegalSection("8. المعالجة خارج المملكة", "8. Processing outside Saudi Arabia", [
            ("تُخزّن البيانات وتُعالج خارج المملكة العربية السعودية لدى مزودي الاستضافة والذكاء الاصطناعي. ويقتصر النقل على ما يلزم لتشغيل الخدمة المطلوبة ودعمها وحمايتها.",
             "Data is stored and processed outside the Kingdom of Saudi Arabia by hosting and AI providers. Transfers are limited to what is necessary to operate, support and protect the requested service."),
            ("للمستخدم أن يطلب المعلومات اللازمة لفهم نقل بياناته والضمانات المتصلة به عبر وسيلة التواصل المبينة في هذه السياسة.",
             "The user may request the information needed to understand the transfer of the user's data and the related safeguards through the contact channel stated in this policy.")
        ]),
        LegalSection("9. مدد الاحتفاظ", "9. Retention periods", [
            ("بيانات الحساب والتعلّم، وذاكرة المكالمات، ونتائج «مدرّبك»: إلى أن يحذفها المستخدم أو يحذف حسابه.",
             "Account and learning data, call memory and the results of Your coach: until the user deletes them or deletes the account."),
            ("جلسة تسجيل الدخول: 30 يومًا. وسجل العمليات المرتبط بالحساب: 180 يومًا. وعدّاد وحدات الذكاء الاصطناعي: 3 أيام. وسجلات الدوري الأسبوعي: 42 يومًا. وسجل قرارات الخطة: سنة واحدة.",
             "Sign-in session: 30 days. Operations log linked to the account: 180 days. AI unit counter: 3 days. Weekly league records: 42 days. Plan decision log: one year."),
            ("تقارير التشخيص: 30 يومًا، ثم تُحذف في أول مراجعة لاحقة.",
             "Diagnostic reports: 30 days, then deleted at the next review."),
            ("سجل التكلفة: يُحتفظ بنوع العملية ووقتها وحجمها وتكلفتها لمدة 12 شهرًا على الأقل، دون نصوص المستخدم ودون معرّف حسابه.",
             "Cost ledger: the type, time, size and cost of an operation are kept for at least 12 months, without the user's texts and without an account identifier."),
            ("قد يتأخر حذف البيانات المنتهية مدتها مدة وجيزة إلى موعد المراجعة الدورية التالية.",
             "Deletion of expired data may be delayed briefly until the next periodic review.")
        ]),
        LegalSection("10. حذف الحساب والبيانات", "10. Deleting the account and data", [
            ("للمستخدم حذف حسابه من صفحة الحساب. ويشمل الحذف بيانات الحساب والتعلّم، وذاكرة المكالمات، ونتائج «مدرّبك»، والشهادات، وعضوية المجموعات، وسجل قرارات الخطة، وسجلات الدوري والعمليات المرتبطة بالحساب. وهو نهائي ولا يمكن التراجع عنه.",
             "The user may delete the account from the Account page. Deletion covers account and learning data, call memory, the results of Your coach, certificates, group memberships, the plan decision log, and league and operations records linked to the account. It is final and cannot be undone."),
            ("لا يشمل الحذف تقارير التشخيص التي سبق إرسالها، ولا المقاطع الصوتية غير المرتبطة بحساب، ولا سجل التكلفة، وتسري عليها المدد المبينة أعلاه. ولا يشمل النسخ المحفوظة على الجهاز، وتُزال بحذف التطبيق.",
             "Deletion does not cover diagnostic reports already sent, audio clips not linked to an account, or the cost ledger, to which the periods above apply. It does not cover copies stored on the device, which are removed by deleting the app."),
            ("للمستخدم حذف ذاكرة المكالمات ونتائج «مدرّبك» دون حذف الحساب من «الإعدادات ثم الخصوصية».",
             "The user may delete call memory and the results of Your coach without deleting the account in Settings › Privacy.")
        ]),
        LegalSection("11. البيانات المحفوظة على الجهاز", "11. Data stored on the device", [
            ("تبقى على الجهاز ولا تُرفع: صورة الملف الشخصي، وتسجيلات «صوتي كل شهر»، والدروس المستوردة، ومسودات الكتابة ما لم يُطلب تصحيحها، والأصوات المنزّلة، وسجل التشخيص ما لم يُرسل.",
             "The following remain on the device and are not uploaded: the profile photo, My voice each month recordings, imported lessons, writing drafts unless a correction is requested, downloaded voices, and the diagnostic log unless it is sent."),
            ("يُحفظ رمز جلسة الدخول في مخزن المفاتيح المحمي في النظام. وتُنشأ التذكيرات على الجهاز ولا تمر بخوادمنا.",
             "The sign-in token is stored in the system's protected keychain. Reminders are created on the device and do not pass through our servers.")
        ]),
        LegalSection("12. أذونات الجهاز", "12. Device permissions", [
            ("الميكروفون: للمكالمات وتمارين الكلام. والتعرّف على الكلام: لتحويل النطق إلى نص. والكاميرا والصور: لقراءة نص أو اختيار صورة الملف الشخصي. والإشعارات: للتذكير.",
             "Microphone: for calls and speaking exercises. Speech recognition: to convert speech to text. Camera and photos: to read a text or choose a profile photo. Notifications: for reminders."),
            ("الأذونات اختيارية، ويمكن سحبها من إعدادات الجهاز. ويتوقف عندئذ ما يعتمد عليها وحده.",
             "Permissions are optional and may be withdrawn in the device settings. Only what depends on them then stops working.")
        ]),
        LegalSection("13. أمن البيانات", "13. Security", [
            ("تُنقل البيانات عبر اتصال مشفّر، وتخضع الخوادم لضوابط وصول. ولا يوجد نظام خالٍ من المخاطر، ولا نضمن أمنًا مطلقًا.",
             "Data is transmitted over an encrypted connection and servers are subject to access controls. No system is free of risk, and we do not guarantee absolute security."),
            ("عند وقوع حادث يمس البيانات الشخصية، تُتخذ إجراءات الاحتواء، ويُبلَّغ أصحاب البيانات والجهة المختصة متى تحققت شروط الإبلاغ نظامًا.",
             "If an incident affects personal data, containment measures are taken, and data subjects and the competent authority are notified where the statutory conditions for notification are met.")
        ]),
        LegalSection("14. حقوق المستخدم", "14. The user's rights", [
            ("للمستخدم، وفق نظام حماية البيانات الشخصية، العلم بمعالجة بياناته، والوصول إليها، والحصول على نسخة منها، وطلب تصحيحها أو إتلافها، والعدول عن موافقته. ولا يؤثر العدول في مشروعية معالجة سبقته.",
             "Under the Personal Data Protection Law, the user may be informed of the processing, access the data, obtain a copy, request correction or destruction, and withdraw consent. Withdrawal does not affect the lawfulness of earlier processing."),
            ("تُقدَّم الطلبات عبر البريد \(contact)، ويُرد عليها خلال ثلاثين يومًا، مع بيان أي تمديد جائز وسببه. وقد تُطلب معلومات متناسبة للتحقق من صفة مقدم الطلب.",
             "Requests are submitted to \(contact) and answered within thirty days, with notice of any permitted extension and its reason. Proportionate information may be requested to verify the applicant's authority."),
            ("للمستخدم تقديم شكوى إلى الهيئة السعودية للبيانات والذكاء الاصطناعي عبر قنواتها الرسمية.",
             "The user may lodge a complaint with the Saudi Data and Artificial Intelligence Authority through its official channels.")
        ]),
        LegalSection("15. القاصرون", "15. Minors", [
            ("الحساب والخدمات المتصلة بالإنترنت، ومنها خدمات الذكاء الاصطناعي، مخصصة لمن أتموا الثامنة عشرة. ولا نجمع عن علم بيانات من هم دون ذلك، وتُحذف متى تبيّن وجودها.",
             "The account and online services, including AI services, are intended for persons aged eighteen or older. We do not knowingly collect data from younger persons, and such data is deleted when identified.")
        ]),
        LegalSection("16. التعديل واللغة والتواصل", "16. Changes, language and contact", [
            ("يُبيَّن تاريخ السريان في أول السياسة. ولا يجيز تعديلها وحده استخدام بيانات سابقة لغرض جديد. ويُعلن عن التعديل الجوهري داخل التطبيق.",
             "The effective date appears at the beginning of the policy. Amending it does not by itself permit existing data to be used for a new purpose. Material changes are announced in the app."),
            ("النص العربي هو المعتمد عند الاختلاف. وللاستفسار: \(contact)، أو ‎@x_Abdulla0 على منصة X.",
             "The Arabic text prevails in case of discrepancy. For enquiries: \(contact), or @x_Abdulla0 on X.")
        ])
    ] }

    // MARK: - Terms

    static var termsIntro: String {
        LE("تنظّم هذه الشروط العلاقة بين مشغّل تطبيق EnglishNova ومستخدمه، وتُقرأ مع سياسة الخصوصية.",
           "These terms govern the relationship between the operator of the EnglishNova app and its user, and are read together with the privacy policy.")
    }

    static var terms: [LegalSection] { [
        LegalSection("1. الخدمة والمشغّل", "1. The service and its operator", [
            ("EnglishNova تطبيق تعليمي للغة الإنجليزية يُشغَّل من المملكة العربية السعودية، ويشمل الدروس والتدريبات والاختبارات التدريبية والمكتبة، وخدمات متصلة بالإنترنت منها المكالمات والمحادثة والتصحيح والتخصيص.",
             "EnglishNova is an English-language learning app operated from the Kingdom of Saudi Arabia. It comprises lessons, exercises, practice tests and a library, together with online services including calls, chat, correction and personalisation."),
            ("استخدام التطبيق يعني قبول هذه الشروط. ومن لا يقبلها فعليه الامتناع عن استخدامه.",
             "Use of the app constitutes acceptance of these terms. A person who does not accept them must refrain from using it.")
        ]),
        LegalSection("2. الأهلية", "2. Eligibility", [
            ("يُشترط لإنشاء الحساب واستخدام الخدمات المتصلة بالإنترنت إتمام الثامنة عشرة وتوافر الأهلية النظامية.",
             "Creating an account and using online services requires the user to be eighteen or older and to have legal capacity."),
            ("لا تُعد الإعاقة بذاتها نقصًا في الأهلية، ولا يُطلب بسببها موافقة شخص آخر.",
             "Disability does not in itself constitute lack of capacity, and does not require another person's consent.")
        ]),
        LegalSection("3. الحساب", "3. Account", [
            ("يلتزم المستخدم بتقديم بريد إلكتروني يملكه، وبالمحافظة على سرية بيانات دخوله، وبإبلاغنا عند الاشتباه في استخدام حسابه دون إذنه.",
             "The user must provide an email address the user owns, keep sign-in details confidential, and notify us of any suspected unauthorised use of the account."),
            ("للمستخدم حذف حسابه في أي وقت من داخل التطبيق، وفق ما تبينه سياسة الخصوصية.",
             "The user may delete the account at any time in the app, as set out in the privacy policy.")
        ]),
        LegalSection("4. طبيعة الخدمة التعليمية", "4. Nature of the educational service", [
            ("الغرض من التطبيق تعليمي. ولا يضمن المشغّل بلوغ مستوى محدد، أو درجة في اختبار، أو قبولًا دراسيًا، أو وظيفة.",
             "The purpose of the app is educational. The operator does not guarantee a particular level, test score, academic admission or employment."),
            ("تقديرات المستوى ودرجات الاختبارات التدريبية مؤشرات تعليمية، وليست نتائج رسمية. ولا يمثل التطبيق أي جهة اختبار ولا يرتبط بها.",
             "Level estimates and practice-test scores are educational indicators, not official results. The app does not represent and is not affiliated with any testing body."),
            ("تفيد شهادة الإتمام بإنهاء دروس المستوى داخل التطبيق، وليست مؤهلًا معتمدًا. ويجب أن تصدر باسم المستخدم نفسه.",
             "A completion certificate records completion of a level's lessons in the app and is not an accredited qualification. It must be issued in the user's own name.")
        ]),
        LegalSection("5. خدمات الذكاء الاصطناعي", "5. AI services", [
            ("تُنشأ ردود المدرّس، والتصحيح، والشرح، والتخصيص، والقصص، والأخبار، والأصوات الطبيعية آليًا. وقد تتضمن خطأ أو نقصًا، فلا يُعتمد عليها وحدها في أمر مهم.",
             "The tutor's replies, corrections, explanations, personalisation, stories, news and natural voices are generated automatically. They may contain errors or omissions and must not be the sole basis for any important matter."),
            ("المدرّس ومدرّبك نظامان آليان وليسا شخصين. ولا تُعد مخرجاتهما استشارة مهنية.",
             "The tutor and Your coach are automated systems, not persons. Their output does not constitute professional advice."),
            ("شارك في إعداد جزء من المحتوى أدوات آلية، ثم روجع. وللمستخدم الإبلاغ عن أي خطأ من داخل السؤال نفسه.",
             "Automated tools contributed to part of the content, which was then reviewed. The user may report an error from within the question itself.")
        ]),
        LegalSection("6. حدود الاستخدام", "6. Usage limits", [
            ("لخدمات الذكاء الاصطناعي والمكالمات حد يومي لكل مستخدم وحد إجمالي للخدمة، ولكل مكالمة مدة قصوى. وللمشغّل تعديل هذه الحدود لحماية الخدمة وضبط تكلفتها.",
             "AI services and calls are subject to a daily limit per user, an overall service limit and a maximum length per call. The operator may adjust these limits to protect the service and control its cost."),
            ("لا يؤثر بلوغ الحد في الدروس والمراجعة والخطة اليومية ولا في التقدم المحفوظ.",
             "Reaching a limit does not affect lessons, review, the daily plan or saved progress.")
        ]),
        LegalSection("7. النقاط والدوري والمجموعات", "7. Points, league and groups", [
            ("النقاط والسلسلة والدوري والأوسمة وسائل تحفيز لا قيمة مالية لها، ولا تُستبدل ولا تُنقل.",
             "Points, streaks, the league and badges are motivational tools with no monetary value and may not be exchanged or transferred."),
            ("يجوز استبعاد من يتلاعب بالنقاط أو يستخدم اسم عرض مسيئًا من الدوري أو المجموعات.",
             "A user who manipulates points or uses an offensive display name may be excluded from the league or groups.")
        ]),
        LegalSection("8. الاستخدام المحظور", "8. Prohibited use", [
            ("يُحظر تعطيل الخدمة، أو تجاوز حدودها، أو محاولة الوصول إلى حسابات الآخرين أو بياناتهم، أو استخراج مفاتيحها، أو استخدامها في ما يخالف الأنظمة.",
             "It is prohibited to disrupt the service, circumvent its limits, attempt to access other users' accounts or data, extract its keys, or use it in breach of the law."),
            ("يُحظر دفع المدرّس إلى إنتاج محتوى مسيء، أو استخدام المكالمات لغير التعلّم.",
             "It is prohibited to induce the tutor to produce abusive content or to use calls for purposes other than learning.")
        ]),
        LegalSection("9. محتوى المستخدم", "9. User content", [
            ("تبقى حقوق ما يكتبه المستخدم أو يستورده لصاحبها. ويمنح المستخدم المشغّل إذنًا محدودًا بمعالجته بالقدر اللازم لتقديم الخدمة المطلوبة.",
             "Rights in what the user writes or imports remain with their owner. The user grants the operator limited permission to process it to the extent necessary to provide the requested service."),
            ("لا يجوز استيراد نص لا يملك المستخدم حق استخدامه، أو نص سري، أو نص يتضمن بيانات شخصية لغيره دون سند.",
             "The user must not import a text the user has no right to use, a confidential text, or a text containing another person's personal data without a legal basis.")
        ]),
        LegalSection("10. الملكية الفكرية والترخيص", "10. Intellectual property and licence", [
            ("محتوى التطبيق وبرمجياته واسمه محمية نظامًا. ويُمنح المستخدم ترخيصًا شخصيًا غير حصري وغير قابل للتحويل لاستخدام التطبيق على أجهزته.",
             "The app's content, software and name are protected by law. The user is granted a personal, non-exclusive, non-transferable licence to use the app on the user's devices."),
            ("لا يجوز نسخ المحتوى أو إعادة نشره أو استغلاله تجاريًا دون إذن كتابي، مع مراعاة ما يجيزه النظام.",
             "The content may not be copied, republished or commercially exploited without written permission, subject to what the law permits.")
        ]),
        LegalSection("11. المقابل المالي", "11. Charges", [
            ("الخدمة متاحة حاليًا دون مقابل. وإذا استُحدثت خدمة مدفوعة، بُيّن سعرها وشروط إلغائها واستردادها قبل الشراء، ولا تُفرض رسوم بأثر رجعي.",
             "The service is currently provided free of charge. If a paid service is introduced, its price and its cancellation and refund terms will be stated before purchase, and no charge will apply retroactively.")
        ]),
        LegalSection("12. توفر الخدمة", "12. Availability", [
            ("قد تتوقف الخدمات المتصلة بالإنترنت للصيانة أو لعطل أو لتوقف مزوّد خارجي. ويجوز تعديل الميزات أو إيقافها، مع بيان التغيير الجوهري بالوسيلة المناسبة.",
             "Online services may be interrupted for maintenance, faults or the unavailability of an external provider. Features may be changed or withdrawn, and material changes are communicated by appropriate means.")
        ]),
        LegalSection("13. تعليق الوصول", "13. Suspension", [
            ("للمشغّل تقييد الوصول بالقدر اللازم لمعالجة مخالفة لهذه الشروط أو خطر أمني أو تنفيذ التزام نظامي، ويُبيَّن السبب متى أمكن. وللمستخدم طلب مراجعة الإجراء.",
             "The operator may restrict access to the extent necessary to address a breach of these terms or a security risk, or to comply with a legal obligation, stating the reason where possible. The user may request a review.")
        ]),
        LegalSection("14. الضمان والمسؤولية", "14. Warranties and liability", [
            ("تُقدَّم الخدمة بحالتها المتاحة، دون ضمان خلوها من الخطأ أو استمرارها دون انقطاع.",
             "The service is provided as available, without warranty that it is free of errors or uninterrupted."),
            ("تُحدَّد مسؤولية كل طرف وفق النظام. ولا تستبعد هذه الشروط مسؤولية لا يجوز استبعادها نظامًا، ومنها المسؤولية عن الغش والخطأ الجسيم والإخلال بحماية البيانات الشخصية.",
             "Each party's liability is determined under applicable law. These terms do not exclude liability that cannot lawfully be excluded, including liability for fraud, gross fault and infringement of personal data protection.")
        ]),
        LegalSection("15. أحكام متجر التطبيقات", "15. App store provisions", [
            ("إذا نُزّل التطبيق من App Store، فالمشغّل وحده المسؤول عنه وعن دعمه، وليست Apple طرفًا في هذه الشروط، وتستفيد من أحكام الترخيص في الحدود التي تقررها قواعد المتجر.",
             "If the app is downloaded from the App Store, the operator alone is responsible for it and its support. Apple is not a party to these terms and benefits from the licence provisions to the extent set by the store's rules.")
        ]),
        LegalSection("16. التعديل والنظام الواجب التطبيق", "16. Changes and governing law", [
            ("تسري التعديلات من تاريخها دون أثر رجعي، ويُعلن الجوهري منها داخل التطبيق. ولا يُعد استمرار الاستخدام تنازلًا عن حق نظامي.",
             "Amendments take effect from their date without retroactive effect, and material ones are announced in the app. Continued use does not waive a statutory right."),
            ("تخضع هذه الشروط لأنظمة المملكة العربية السعودية، وتختص جهاتها القضائية بالمنازعات الناشئة عنها. والنص العربي هو المعتمد عند الاختلاف.",
             "These terms are governed by the laws of the Kingdom of Saudi Arabia, whose judicial authorities have jurisdiction over disputes arising from them. The Arabic text prevails in case of discrepancy."),
            ("للتواصل: \(contact)، أو ‎@x_Abdulla0 على منصة X.", "Contact: \(contact), or @x_Abdulla0 on X.")
        ])
    ] }

    // MARK: - Accessibility

    static var accessibilityIntro: String {
        LE("يلتزم مشغّل EnglishNova بإتاحة التطبيق للأشخاص ذوي الإعاقة، ويتخذ إرشادات WCAG 2.2 بالمستوى AA وإرشادات Apple للوصولية مرجعًا له.",
           "The operator of EnglishNova is committed to making the app accessible to persons with disabilities, and takes WCAG 2.2 Level AA and Apple's accessibility guidelines as its reference.")
    }

    static var accessibility: [LegalSection] { [
        LegalSection("1. حالة المطابقة", "1. Conformance status", [
            ("صُمم التطبيق ليعمل كاملًا بقارئ الشاشة VoiceOver. ويستند هذا البيان إلى مراجعة داخلية، ولم يخضع التطبيق لتقييم من جهة خارجية مستقلة.",
             "The app is designed to be fully usable with the VoiceOver screen reader. This statement is based on internal review; the app has not been assessed by an independent external body.")
        ]),
        LegalSection("2. قارئ الشاشة وبرايل", "2. Screen reader and braille", [
            ("لكل عنصر تفاعلي اسم ووظيفة وحالة، والعناوين معلّمة للتنقل بالدوّار، والصور موصوفة نصًا، والعناصر الزخرفية مستبعدة.",
             "Every interactive element has a name, a role and a state; headings are marked for rotor navigation; images have text descriptions; and decorative elements are excluded."),
            ("النص الإنجليزي معلّم بلغته، فيُنطق بصوت إنجليزي ويصل إلى السطر الإلكتروني صحيحًا.",
             "English text is marked with its language, so it is spoken by an English voice and reaches a braille display correctly."),
            ("تُعلن نتيجة الإجابة، واكتمال الخطوة، والوقت المتبقي في الاختبار عند 10 و5 ودقيقة واحدة.",
             "The result of an answer, the completion of a step, and the time remaining in a test at 10, 5 and 1 minutes are announced."),
            ("النقر المزدوج بإصبعين يعيد صوت السؤال أو يبدأ التسجيل ويوقفه. وإيماءة الرجوع تطلب التأكيد قبل مغادرة درس أو اختبار.",
             "A two-finger double-tap replays the question's audio, or starts and stops recording. The escape gesture asks for confirmation before leaving a lesson or test.")
        ]),
        LegalSection("3. الرؤية والحركة", "3. Vision and motor", [
            ("يدعم التطبيق أحجام الخط الديناميكية، وتقليل الحركة، والوضع الداكن. ولا تُنقل أي معلومة باللون وحده.",
             "The app supports Dynamic Type, Reduce Motion and dark mode. No information is conveyed by colour alone."),
            ("لا يتطلب أي تمرين السحب أو الدقة الحركية. والحد الأدنى لارتفاع الأزرار 44 نقطة.",
             "No exercise requires dragging or fine motor precision. Buttons are at least 44 points high.")
        ]),
        LegalSection("4. السمع والكلام", "4. Hearing and speech", [
            ("لكل نشاط يتطلب الكلام بديل بالكتابة داخل الدروس. ويمكن إعادة الصوت وإبطاؤه، وإظهار نصه بعد الإجابة.",
             "Inside lessons, every activity that requires speech has a written alternative. Audio can be replayed and slowed, and its text shown after answering."),
            ("تتوافر دروس ومحادثات تعمل بالصوت وحده دون لمس الشاشة. ويتيح الاختبار التجريبي وقتًا إضافيًا بنسبة 25٪.",
             "Lessons and conversations that work by voice alone, without touching the screen, are available. Mock tests offer 25% extra time.")
        ]),
        LegalSection("5. القيود المعروفة", "5. Known limitations", [
            ("قد يتأثر التعرّف على الكلام وتقييم النطق بالضوضاء واللكنة ونوع الميكروفون. وقد يتوقف الاستماع للإجابة والهاتف مقفل.",
             "Speech recognition and pronunciation assessment may be affected by noise, accent and microphone type. Listening for an answer may stop while the phone is locked."),
            ("تعتمد قراءة النص من الصور على وضوح الصورة. ولم تُراجع بعد كل شاشات مرجع القواعد والقصص عند أكبر أحجام الخط.",
             "Reading text from images depends on image clarity. Not all grammar reference and story screens have yet been reviewed at the largest text sizes.")
        ]),
        LegalSection("6. الملاحظات والشكاوى", "6. Feedback and complaints", [
            ("تُرسل الملاحظات إلى \(contact) أو ‎@x_Abdulla0 على منصة X، مع ذكر الشاشة والتقنية المساعدة المستخدمة. وتُعالج عوائق الوصول بأولوية.",
             "Feedback is sent to \(contact) or @x_Abdulla0 on X, stating the screen and the assistive technology used. Accessibility barriers are handled as a priority."),
            ("يمكن إرفاق رمز تقرير التشخيص من «الإعدادات ثم الدليل والمساعدة ثم التشخيص والدعم».",
             "A diagnostic report code may be attached from Settings › Guide and help › Diagnostics and support.")
        ])
    ] }
}
