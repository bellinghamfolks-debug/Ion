import SwiftUI

private struct LegalSection: Identifiable {
    let id = UUID()
    let title: String
    let paragraphs: [String]
}

private struct LegalDocumentView: View {
    let title: String
    let updated: String
    let intro: String
    let sections: [LegalSection]

    var body: some View {
        List {
            Section {
                Text(intro)
                    .font(.subheadline)
                Text(updated)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ForEach(sections) { section in
                Section(section.title) {
                    ForEach(section.paragraphs, id: \.self) { paragraph in
                        Text(paragraph)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PrivacyView: View {
    var body: some View {
        LegalDocumentView(
            title: L("سياسة الخصوصية"),
            updated: LE("آخر تحديث: 31 ديسمبر 2026 (الإصدار 3.3)", "Last updated: December 31, 2026 (version 3.3)"),
            intro: privacyIntro,
            sections: privacySections
        )
    }

    private var privacyIntro: String {
        if Localizer.shared.isEnglish {
            return "This policy explains what EnglishNova stores, what stays on your device, and what is sent when you use online or AI features."
        }
        return "توضح هذه السياسة ما الذي يحفظه EnglishNova، وما الذي يبقى على جهازك، وما الذي يُرسل عند استخدام الحساب أو الميزات المتصلة بالإنترنت."
    }

    private var privacySections: [LegalSection] {
        if Localizer.shared.isEnglish { return englishPrivacySections }
        return arabicPrivacySections
    }

    private var arabicPrivacySections: [LegalSection] {
        [
            .init(title: "الحساب", paragraphs: [
                "إذا أنشأت حسابًا، يحفظ خادم EnglishNova بريدك الإلكتروني واسم العرض ومعرّف الحساب. كلمة المرور لا تُحفظ كنص قابل للقراءة؛ تُخزّن بصيغة تجزئة آمنة باستخدام scrypt مع ملح عشوائي لكل حساب.",
                "عند تسجيل الدخول باستخدام Google، تُفتح صفحة Google الرسمية في نافذة آمنة، ثم يُرسَل رمز هوية صادرًا من Google إلى خادم EnglishNova مباشرة للتحقق من صحة تسجيل الدخول وربطه بحسابك. لا يحفظ EnglishNova كلمة مرور حساب Google، ولا يطلب صلاحيات Google إضافية خارج بيانات الهوية اللازمة لتسجيل الدخول."
            ]),
            .init(title: "تقدّمك في التعلّم", paragraphs: [
                "عند استخدام المزامنة، يرفع التطبيق نسخة من بيانات تعلّمك إلى حسابك. قد تشمل الدروس والنتائج والنقاط والمراجعات والمفردات والإعدادات وسجل التدريب والأخطاء التعليمية وتقارير النطق المبنية على النص الذي تعرّف إليه النظام.",
                "تُستخدم هذه البيانات لاستعادة تقدّمك على أجهزتك ولتخصيص بعض ميزات التعلّم.",
                "إذا كان لديك حساب، تُحفظ خطة يومك وما أنهيته منها لتجد اليوم نفسه على أجهزتك. ويعدّ الخادم الأخطاء التي تتكرر معك، من أجهزتك ومن مكالماتك، لتدخل في أيامك. وتقف هذه الأعداد إذا أوقفت «التخصيص من تقدّمي».",
                "إذا وافقت على المساعدة في اكتشاف الأسئلة الخطأ، يُرسل عدد الإجابات الصحيحة والخاطئة لكل سؤال، دون اسمك أو حسابك أو إجابتك. الخيار متوقف حتى تختاره، وتوقفه من «الخصوصية» متى شئت. وزر «في السؤال خطأ؟» يرسل بلاغًا عن السؤال وحده، دون اسمك."
            ]),
            .init(title: "الذكاء الاصطناعي", paragraphs: [
                "عند استخدام ميزة تعمل بالذكاء الاصطناعي عبر الإنترنت (المدرّب، الكتابة، الشرح، المدرّب الفوري ونصائحه، القصص التفاعلية، حلقة اليوم)، يُرسل المحتوى اللازم لتنفيذ طلبك إلى خادم EnglishNova، ثم إلى مزوّد ذكاء اصطناعي سحابي يتعامل معه الخادم لإنشاء الرد. لا يُستخدم محتواك لإعلانات.",
                "بحسب الميزة، قد يتضمن الطلب نصك، مستواك، والسياق التعليمي المطلوب. وإذا كنت مسجلًا وتستخدم المزامنة، قد يضيف الخادم ملخصًا محدودًا من ملف تعلّمك، مثل المهارات الأضعف، أخطاء غير محسومة، مؤشرات نطق، عدد مراجعات مستحقة، ونتائج تدريب حديثة.",
                "لا يضع EnglishNova كلمة مرورك أو بريدك الإلكتروني في ملخص التعلّم المرسل إلى الذكاء الاصطناعي.",
                "يمكنك إيقاف التخصيص من «الإعدادات ثم الخصوصية»؛ عندها لا يُستخدم تقدّمك في الردود، ويُحذف ما استنتجه مدرّبك، وتسير أيامك بقواعد التطبيق وحدها.",
                "مدرّبك: إذا كنت مسجلًا والتخصيص مفعّلًا، يقرأ الخادم تقدّمك المتزامن بعد أيام دراستك: نتائجك، وإجاباتك الخاطئة وصوابها، وملاحظات مدرّسك من المكالمات، والكلمات والقواعد التي سألت عنها، وما كتبته أنت لمدرّبك. ومنه يعرف سبب أخطائك، ويكتب لك تدريبات ونصوصًا، ويوجّه أيامك، ويقترح مستواك. هذه نتائج تعليمية يصنعها الذكاء الاصطناعي وقد يخطئ. تراها كلها في «مدرّبك»، وتحذفها من «الخصوصية»، وتحذف ما قلته له من الصفحة نفسها."
            ]),
            .init(title: "المدرّس المباشر (المكالمة)", paragraphs: [
                "أثناء المكالمة يُبث صوتك مباشرة إلى خادم EnglishNova ومنه إلى خدمة الذكاء الاصطناعي ليفهمه المدرّس ويرد بصوت. لا يُحفظ التسجيل الصوتي للمكالمة على الخادم.",
                "قد يُحفظ بعد المكالمة: ملاحظات قصيرة وأخطاء لتذكّرها في المكالمة التالية (إذا فعّلت «المدرّس يتذكّر مكالماتي»)، وملخّص قصير للمكالمة (إذا فعّلت «حفظ ملخّصات المكالمات»)، وإحصاءات فنية مثل مدة المكالمة وكمية الصوت المرسل والمستقبَل لمعرفة الأعطال. يمكنك إيقاف الذاكرة والملخّصات أو حذفهما من «الإعدادات ثم الخصوصية».",
                "للمكالمة حد زمني ورصيد يومي لحماية الخدمة."
            ]),
            .init(title: "اختبار تحديد المستوى", paragraphs: [
                "أسئلة الاختيار من متعدد تُصحَّح على جهازك. إذا كنت مسجلًا وأجبت عن قسمي التحدّث أو الكتابة، يُرسل نص إجابتك المكتوبة أو النص الذي تعرّف إليه الجهاز من كلامك إلى الخادم ومنه إلى خدمة الذكاء الاصطناعي لتقييمه، ولا يُحفظ هذا النص على الخادم. التسجيل الصوتي نفسه لا يُرسل.",
                "تُحفظ نتيجة الاختبار (المستوى ومستوى كل مهارة والثقة وعدد الأسئلة والمدة) في سجلك لتتابع تقدّمك، ويُحفظ تقرير المدرّب مع ملاحظاته. لا تُحفظ إجاباتك على الخادم."
            ]),
            .init(title: "مسار IELTS", paragraphs: [
                "أسئلة Listening وReading والاختبارات التجريبية تُصحَّح على جهازك. في Writing وSpeaking، إذا كنت مسجلًا، يُرسل نص إجابتك المكتوبة أو النص الذي تعرّف إليه الجهاز من كلامك مع السؤال إلى الخادم ومنه إلى خدمة الذكاء الاصطناعي ليقيّمه على معايير IELTS الأربعة. لا يُحفظ نص الإجابة على الخادم، ولا يُرسل التسجيل الصوتي.",
                "يُحفظ في سجلك نوع المهمة والدرجة التقديرية ومدة التدريب لتتابع جاهزيتك. الدرجات تقديرات تدريبية وليست نتائج رسمية."
            ]),
            .init(title: "الأصوات الطبيعية", paragraphs: [
                "تُنشأ الأصوات الطبيعية للجمل التعليمية على الخادم وتُحفظ مؤقتًا على جهازك وعلى الخادم لتسريع تشغيلها لاحقًا. لا يُرسل في هذه العملية شيء من كلامك أو بياناتك الشخصية، بل نص الجملة التعليمية فقط."
            ]),
            .init(title: "الصوت والتعرّف على الكلام", paragraphs: [
                "يستخدم التطبيق خدمات iOS للميكروفون والتعرّف على الكلام عندما تبدأ تدريبًا صوتيًا. طريقة معالجة Apple للصوت تخضع لإعدادات جهازك وسياسات Apple وقد تختلف بحسب اللغة والجهاز والاتصال.",
                "في تدريب النطق والمحادثة النصية يحفظ EnglishNova النتائج التعليمية المشتقة فقط، مثل النص المتعرّف إليه والدرجات والكلمات التي تحتاج إلى مراجعة، ولا يرفع ملف التسجيل الصوتي الخام إلى خادمه. المكالمة المباشرة وتقييم النطق من صوتك استثناءان موضّحان في قسميهما."
            ]),
            .init(title: "تقييم النطق والطلاقة من صوتك", paragraphs: [
                "في «أصوات يصعب نطقها» و«النبر والنغمة» وتمارين التحدّث التي تطلب فيها تقييمًا دقيقًا، وفي «دقيقة بلا توقف»، وفي المحاولتين الأولى والثالثة من «مهمات تكلّم»، يُرسل تسجيلك القصير إلى خادم EnglishNova ومنه إلى خدمة الذكاء الاصطناعي ليُحلَّل، ثم لا يُحفظ على الخادم. تُحفظ في تقدّمك النتيجة والكلمات التي تحتاج إلى تدريب.",
                "تسجيلات «صوتي كل شهر» تبقى على جهازك، ويمكنك حذف أي تسجيل منها. الأنشطة التي لا تطلب فيها تقييمًا لا ترسل صوتك.",
                "في الدرس بلا لمس يتعرّف جهازك على إجابتك بخدمة Apple، ولا يُرسل الصوت إلى خادم EnglishNova."
            ]),
            .init(title: "الأخبار والنصوص التي تستوردها", paragraphs: [
                "في «حوّل أي نص إلى درس» يُرسل النص الذي تلصقه أو تختار ملفه إلى الخادم ومنه إلى خدمة الذكاء الاصطناعي ليكتب منه درسًا. لا يُحفظ النص على الخادم، ويُحفظ الدرس الناتج على جهازك وحده. لا تستورد نصوصًا سرية.",
                "تُكتب أخبار اليوم مرة واحدة لكل مستوى للجميع من مصادر عامة، ولا يدخل فيها شيء من بياناتك."
            ]),
            .init(title: "المجموعات والشهادات", paragraphs: [
                "إذا أنشأت مجموعة أو انضممت إليها برمز، يرى أعضاؤها اسم العرض ونقاط أسبوعك فقط. يمكنك المغادرة متى شئت، ويستطيع منشئ المجموعة إخراج عضو منها.",
                "الشهادة صفحة عامة لا يصل إليها إلا من يملك رمزها، وتعرض الاسم الذي كتبته والمستوى والتاريخ ومعدلك. تُحذف شهاداتك وعضويتك في المجموعات عند حذف حسابك."
            ]),
            .init(title: "تدريب الكتابة", paragraphs: [
                "يُرسل نصك ونوع الكتابة والمهمة إلى الخادم للتقييم. وعند كتابة نسخة محسّنة تُرسل المسودة السابقة أيضًا للمقارنة بينهما."
            ]),
            .init(title: "الدوري الأسبوعي والترتيب", paragraphs: [
                "إذا سجّلت الدخول وزامنت تقدّمك، يحسب الخادم نقاط أسبوعك من سجل نشاطك اليومي المتزامن، ويضعك في مجموعة من حتى 30 متعلّمًا.",
                "يرى أعضاء مجموعتك اسم العرض الخاص بك ونقاط الأسبوع ومركزك فقط، ولا يرون بريدك أو أي بيانات أخرى. يمكنك تغيير اسم العرض من شاشة الحساب. تُحذف سجلات الدوري بعد 42 يومًا."
            ]),
            .init(title: "رصيد المساعد الذكي اليومي", paragraphs: [
                "لحماية الخدمة من الإساءة وضبط تكلفتها، يحسب الخادم عدد «الوحدات» التي استخدمتها في ميزات الذكاء الاصطناعي كل يوم. يُحفظ هذا العدد مع معرّف حسابك وتاريخ اليوم فقط، ويُحذف تلقائيًا بعد ثلاثة أيام.",
                "لا يحتوي هذا العداد على نصوصك أو أسئلتك أو ردود المدرّب."
            ]),
            .init(title: "الكاميرا والصور", paragraphs: [
                "في «اشرح أي نص» تُقرأ الصورة التي تلتقطها أو تختارها على جهازك باستخدام خدمة Apple للتعرّف على النص. لا تُرفع الصورة إلى خادم EnglishNova.",
                "يُرسل النص الذي تراجعه وتؤكده فقط إلى الخادم للحصول على الشرح، ثم إلى خدمة الذكاء الاصطناعي. لا تصوّر بيانات شخصية حساسة إن لم تكن تحتاج شرحها.",
                "تُستخدم الكاميرا ومكتبة الصور أيضًا لاختيار صورة ملفك الشخصي، وتبقى تلك الصورة على جهازك."
            ]),
            .init(title: "التذكيرات", paragraphs: [
                "إذا فعّلت التذكير، يخطط التطبيق إشعارات محلية على جهازك بنص مبني على تقدّمك المحلي، مثل طول السلسلة أو عدد المراجعات المستحقة أو عنوان الدرس التالي. لا تُرسل هذه الإشعارات من خادم EnglishNova ولا تمر عبره."
            ]),
            .init(title: "مكان الحفظ ومدته", paragraphs: [
                "تُحفظ بيانات الحساب والتقدّم المتزامن في خوادم سحابية في أوروبا الغربية (هولندا).",
                "تنتهي جلسة تسجيل الدخول بعد 30 يومًا، وتُحذف أحداث التشغيل بعد 180 يومًا، وعدادات رصيد الذكاء الاصطناعي بعد 3 أيام، وتقارير التشخيص بعد 30 يومًا. يبقى تقدّمك المتزامن وذاكرة المدرّس وما يعرفه مدرّبك عنك إلى أن تحذفها أو تحذف حسابك."
            ]),
            .init(title: "بيانات تبقى على جهازك", paragraphs: [
                "صورة الملف الشخصي المختارة داخل التطبيق تبقى على الجهاز ولا تُرفع إلى خادم EnglishNova.",
                "تبقى على جهازك أيضًا إن لم يكن لديك حساب: خطة يومك وما أنجزته فيها. ويبقى عليه دائمًا: حماية السلسلة قبل المزامنة، ومكانك داخل الدرس، واختيارك للصوت، ونتائج الاختبارات التجريبية قبل المزامنة، وتسجيلات «صوتي كل شهر»، والدروس التي صنعتها من نصوصك، ومسودات دروس الكتابة ما لم تطلب تصحيحها، والأصوات التي نزّلتها.",
                "رمز جلسة تسجيل الدخول يُحفظ في Keychain على الجهاز. كما قد تبقى محادثات المدرّب وملفات النسخ المحلية داخل مساحة التطبيق إلى أن تحذفها أو تحذف التطبيق."
            ]),
            .init(title: "التشخيص", paragraphs: [
                "يسجّل التطبيق على جهازك سجلًا فنيًا للأعطال: الشاشات التي فتحتها، مدة تحميلها، أخطاء الشبكة والصوت، والتعليق والتوقف المفاجئ. لا يتضمن السجل إجاباتك ولا كلامك ولا كلمة مرورك، ويُحذف منه البريد والرموز تلقائيًا.",
                "لا يُرسل هذا السجل إلا إذا ضغطت «أرسل تقرير التشخيص» في «الإعدادات ثم التشخيص والدعم»، أو فعّلت «إرسال التشخيص تلقائيًا عند حدوث مشكلة». يُحفظ التقرير المرسل 30 يومًا ويُعطى رمزًا تشاركه مع الدعم. يمكنك إيقاف التسجيل كليًا أو مسح السجل من الشاشة نفسها."
            ]),
            .init(title: "ما يمكنك التحكم فيه وما لا يمكن", paragraphs: [
                "من «الإعدادات ثم الخصوصية» تتحكم في: ذاكرة المدرّس، والتخصيص من تقدّمك، وملخّصات المكالمات، وإرسال التشخيص تلقائيًا، وتحذف ذاكرة المدرّس وتحليل المدرّب متى شئت.",
                "لا يمكن إيقاف ما تحتاجه الخدمة لتعمل: بيانات الحساب وجلسة الدخول، والتقدّم الذي تختار مزامنته، وعدادات الرصيد اليومي، وسجلات الأمان والحماية من الإساءة، والأحداث الفنية المحدودة. يمكنك دائمًا حذف حسابك وكل ما يخصه."
            ]),
            .init(title: "بيانات التشغيل", paragraphs: [
                "قد يسجل الخادم أحداثًا فنية محدودة لتشغيل الخدمة وتحسينها، مثل استخدام ميزة تعليمية أو مستوى النشاط ووقت حدوثه. لا تُستخدم هذه الأحداث لبيع بياناتك أو لتقديم إعلانات مخصصة داخل EnglishNova.",
                "قد تمر بيانات الخدمة عبر مزودي الاستضافة والبنية التحتية اللازمين لتشغيل الخادم."
            ]),
            .init(title: "حذف الحساب والبيانات", paragraphs: [
                "يمكنك حذف حسابك من شاشة الحساب. يؤدي ذلك إلى حذف الحساب والتقدّم وذاكرة المدرّس وما يعرفه مدرّبك عنك والشهادات وعضوية المجموعات وإعدادات الخصوصية المرتبطة به من خادم EnglishNova.",
                "حذف الحساب لا يمحو تلقائيًا كل نسخة محلية موجودة على جهازك. لحذف البيانات المحلية بالكامل يمكنك حذف التطبيق وبياناته من الجهاز."
            ]),
            .init(title: "المشاركة والبيع", paragraphs: [
                "لا يبيع EnglishNova بياناتك الشخصية للمعلنين، ولا يشاركها لأغراض الإعلانات السلوكية.",
                "تُشارك البيانات مع خدمات خارجية فقط بالقدر اللازم لتقديم الوظائف التي تستخدمها، مثل Google للتحقق من تسجيل الدخول، ومزوّد الذكاء الاصطناعي السحابي للميزات التي تختار تشغيلها، ومزوّد الاستضافة، أو خدمات Apple على جهازك للميكروفون والتعرّف على الكلام."
            ]),
            .init(title: "تواصل معنا", paragraphs: [
                "للاستفسار عن الخصوصية أو طلب المساعدة بشأن بياناتك، تواصل عبر البريد ubdallahalrashdee@gmail.com أو حساب X: @x_Abdulla0."
            ])
        ]
    }

    private var englishPrivacySections: [LegalSection] {
        [
            .init(title: "Account", paragraphs: [
                "If you create an account, the EnglishNova server stores your email address, display name, and account identifier. Passwords are not stored as readable text; they are hashed using scrypt with a random salt per account.",
                "When you sign in with Google, Google's own page opens in a secure window and a Google ID token is sent directly to the EnglishNova server so the server can verify the sign-in and connect it to your account. EnglishNova does not store your Google password or request additional Google permissions beyond the identity data needed for sign-in."
            ]),
            .init(title: "Learning progress", paragraphs: [
                "When sync is used, the app uploads a copy of your learning data to your account. This can include lessons, scores, points, reviews, vocabulary, settings, practice history, learning mistakes, and text-based pronunciation reports.",
                "This data is used to restore progress across devices and personalize learning features.",
                "If you have an account, your day's plan and what you finished of it are kept so you find the same day on your devices. The server also counts mistakes that keep coming back, from your devices and your calls, so they can join your days. These counts stop if you turn off Personalise from my progress.",
                "If you agree to help find questions with mistakes, we receive how many times each question was right or wrong, without your name, account or answer. It is off until you choose it, and you can turn it off in Privacy at any time. The “Something wrong with the question?” button reports that one question, without your name."
            ]),
            .init(title: "Artificial intelligence", paragraphs: [
                "When you use an online AI feature (tutor, writing, explanations, the instant coach and its tips, interactive stories, the daily episode), the content needed for your request is sent to the EnglishNova server and then to a cloud AI provider the server works with to generate a response. Your content is not used for advertising.",
                "Depending on the feature, this may include your text, level, and relevant learning context. If you are signed in and syncing, the server may add a limited learning summary such as weaker skills, unresolved learning mistakes, pronunciation indicators, due-review counts, and recent practice results.",
                "EnglishNova does not include your password or email address in the learning summary sent to the AI.",
                "You can turn personalisation off in Settings › Privacy; your progress is then not used in replies what your coach concluded is deleted, and your days follow the app's own rules.",
                "Your coach: if you are signed in and personalisation is on, the server reads your synced progress after your study days: your results, your wrong answers and the right ones, your tutor's notes from calls, the words and rules you asked about, and what you wrote to your coach. From these it finds out why your mistakes happen, writes practice and texts for you, guides your days and suggests your level. These are educational results made by AI and can be wrong. You see all of them on the Your coach page, delete them in Privacy, and take back what you told your coach on the same page."
            ]),
            .init(title: "Live tutor (calls)", paragraphs: [
                "During a call your voice is streamed live to the EnglishNova server and from there to the AI service so the tutor can understand you and reply by voice. The call's audio recording is not stored on the server.",
                "After a call the server may keep: short notes and mistakes to remember next time (if My tutor remembers my calls is on), a short call summary (if Keep call summaries is on), and technical statistics such as call length and how much audio was sent and received, to find faults. You can turn memory and summaries off or delete them in Settings › Privacy.",
                "Calls have a time limit and a daily allowance to protect the service."
            ]),
            .init(title: "Placement test", paragraphs: [
                "Multiple-choice questions are marked on your device. If you are signed in and answer the speaking or writing parts, your written text, or the text your device recognised from your speech, is sent to the server and on to the AI service to be rated; that text is not kept on the server. The audio recording itself is not sent.",
                "The test outcome (level, the level of each skill, confidence, number of questions and time) is kept in your history so you can follow your progress, and the coach's report is kept with its notes. Your answers are not kept on the server."
            ]),
            .init(title: "IELTS track", paragraphs: [
                "Listening, Reading and the mock tests are marked on your device. For Writing and Speaking, if you are signed in, your written answer or the text your device recognised from your speech is sent with the question to the server and on to the AI service to be marked on the four IELTS criteria. The answer text is not kept on the server, and no audio is sent.",
                "Your history keeps the task type, the estimated band and the practice time so you can follow your readiness. Bands are practice estimates, not official results."
            ]),
            .init(title: "Natural voices", paragraphs: [
                "Natural voices for learning sentences are generated on the server and cached on your device and the server so they play faster later. Only the learning sentence's text is sent, never your speech or personal data."
            ]),
            .init(title: "Speech recognition", paragraphs: [
                "The app uses iOS microphone and speech-recognition services when you start voice practice. Apple's processing depends on your device, language, connectivity, settings, and Apple policies.",
                "In pronunciation and text conversation practice EnglishNova keeps only educational results such as recognized text and scores, and does not upload the raw audio file. Live tutor calls and assessments of your voice are exceptions, described in their own sections."
            ]),
            .init(title: "Pronunciation and fluency from your voice", paragraphs: [
                "In Hard sounds, Stress and tune, speaking exercises where you ask for a precise assessment, and One minute non-stop, your short recording is sent to the EnglishNova server and on to the AI service to be analysed, and is then not kept on the server. The result and the words to practise are saved in your progress.",
                "Recordings in My voice each month stay on your device, and you can delete any of them. Activities where you don't ask for an assessment don't send your voice.",
                "In a hands-free lesson your device recognises your answer with Apple's service; the audio isn't sent to the EnglishNova server."
            ]),
            .init(title: "News and texts you import", paragraphs: [
                "In Turn any text into a lesson, the text you paste or the file you choose is sent to the server and on to the AI service, which writes a lesson from it. The text isn't kept on the server; the finished lesson is saved only on your device. Don't import confidential texts.",
                "Daily news is written once per level for everyone from public sources, and uses none of your data."
            ]),
            .init(title: "Groups and certificates", paragraphs: [
                "If you create a group or join one with a code, its members see only your display name and your points this week. You can leave at any time, and the person who created the group can remove a member.",
                "A certificate is a public page reachable only with its code. It shows the name you typed, the level, the date and your average. Your certificates and group memberships are deleted with your account."
            ]),
            .init(title: "Writing coach", paragraphs: [
                "Your text, writing type and task are sent to the server for feedback. When you write an improved version, the previous draft is sent too so both can be compared."
            ]),
            .init(title: "Weekly league and rankings", paragraphs: [
                "If you sign in and sync, the server sums your weekly points from your synced daily activity and places you in a group of up to 30 learners.",
                "Members of your group see only your display name, weekly points and rank, never your email or other data. You can change your display name on the Account screen. League records are deleted after 42 days."
            ]),
            .init(title: "Daily AI allowance", paragraphs: [
                "To prevent abuse and control cost, the server counts the AI units you use each day. Only your account identifier, the date and the count are stored, and the counter is deleted automatically after three days.",
                "The counter does not contain your text, questions or tutor replies."
            ]),
            .init(title: "Camera and photos", paragraphs: [
                "In Explain any text, the photo you take or pick is read on your device with Apple's text recognition. The photo is not uploaded to the EnglishNova server.",
                "Only the text you review and confirm is sent to the server for the explanation, and then to the AI service. Avoid photographing sensitive personal information you don't need explained.",
                "The camera and photo library are also used to choose your profile photo, which stays on your device."
            ]),
            .init(title: "Reminders", paragraphs: [
                "If you turn on reminders, the app plans local notifications on your device using your local progress, such as your streak, due reviews or the next lesson title. They are not sent from or through the EnglishNova server."
            ]),
            .init(title: "Where and how long data is kept", paragraphs: [
                "Account data and synced progress are stored on cloud servers in Western Europe (the Netherlands).",
                "Sign-in sessions expire after 30 days, operational events are deleted after 180 days, AI allowance counters after 3 days, and diagnostic reports after 30 days. Synced progress, tutor memory and what your coach knows about you are kept until you delete them or your account."
            ]),
            .init(title: "Data on your device", paragraphs: [
                "Your in-app profile photo remains on your device. The sign-in session token is stored in Keychain. Tutor history and local backup files may also remain in the app's local storage until removed.",
                "Without an account, your day's plan and progress stay on your device too. Always on your device: streak freezes before sync, your place inside a lesson, your voice choice, mock-test results before sync, My voice each month recordings, lessons made from your texts, drafts in writing lessons unless you ask for a correction, and downloaded voices."
            ]),
            .init(title: "Diagnostics", paragraphs: [
                "The app keeps a technical log on your device to find faults: screens opened, how long they took to load, network and audio errors, hangs and crashes. It never contains your answers, what you say or your password, and emails and tokens are removed automatically.",
                "The log is sent only when you tap Send the diagnostics report in Settings › Diagnostics and support, or turn on Send diagnostics automatically when a problem happens. A sent report is kept for 30 days and gets a code you can share with support. You can turn recording off entirely or clear the log on the same screen."
            ]),
            .init(title: "What you can and cannot control", paragraphs: [
                "In Settings › Privacy you control tutor memory, personalisation from your progress, call summaries and automatic diagnostics, and you can delete the tutor's memory and what your coach knows about you at any time.",
                "What the service needs to work cannot be turned off: account data and sign-in session, the progress you choose to sync, daily allowance counters, security and abuse-prevention records, and limited technical events. You can always delete your account and everything about it."
            ]),
            .init(title: "Operational data", paragraphs: [
                "The server may record limited technical events needed to operate and improve the service, such as use of a learning feature, level, and event time. EnglishNova does not sell this data to advertisers or use it for behavioral advertising.",
                "Service data may pass through hosting and infrastructure providers required to operate the server."
            ]),
            .init(title: "Account deletion", paragraphs: [
                "You can delete your account from the Account screen. This deletes the account, synced progress, tutor memory, what your coach knows about you, certificates, group memberships and privacy settings from the EnglishNova server.",
                "Deleting the account does not automatically erase every local copy on your device. Deleting the app and its data removes the app's local storage."
            ]),
            .init(title: "Sharing and sale", paragraphs: [
                "EnglishNova does not sell your personal data to advertisers or share it for behavioral advertising.",
                "Data is shared with external services only as needed for features you choose to use, such as Google to verify sign-in, the cloud AI provider for AI features you choose to use, hosting infrastructure required to operate the service, or Apple services on your device for microphone and speech recognition."
            ]),
            .init(title: "Contact", paragraphs: [
                "For privacy questions or help with your data, contact ubdallahalrashdee@gmail.com or @x_Abdulla0 on X."
            ])
        ]
    }
}

struct TermsOfUseView: View {
    var body: some View {
        LegalDocumentView(
            title: L("شروط الاستخدام"),
            updated: LE("آخر تحديث: 31 ديسمبر 2026 (الإصدار 3.3)", "Last updated: December 31, 2026 (version 3.3)"),
            intro: termsIntro,
            sections: termsSections
        )
    }

    private var termsIntro: String {
        if Localizer.shared.isEnglish {
            return "By using EnglishNova, you agree to use the app and its online services under these terms."
        }
        return "باستخدام EnglishNova، فإنك توافق على استخدام التطبيق وخدماته المتصلة بالإنترنت وفق هذه الشروط."
    }

    private var termsSections: [LegalSection] {
        if Localizer.shared.isEnglish { return englishTermsSections }
        return arabicTermsSections
    }

    private var arabicTermsSections: [LegalSection] {
        [
            .init(title: "الغرض من التطبيق", paragraphs: [
                "EnglishNova أداة تعليمية لتعلّم الإنجليزية والتدرّب عليها. لا يضمن التطبيق درجة محددة في IELTS أو STEP أو أي اختبار، ولا يضمن نتيجة دراسية أو وظيفية بعينها.",
                "تقديرات المستوى والدرجات داخل التطبيق مؤشرات تعليمية تساعدك على المتابعة، وليست شهادات رسمية لمستوى CEFR."
            ]),
            .init(title: "الذكاء الاصطناعي", paragraphs: [
                "قد تتضمن بعض الميزات ردودًا منشأة بالذكاء الاصطناعي. يمكن أن تكون هذه الردود غير دقيقة أو ناقصة، لذلك لا تعتمد عليها وحدها في قرار مهم أو في معلومة تحتاج إلى تحقق متخصص.",
                "يحاول التطبيق تكييف الرد مع مستواك وأدائك، لكن التخصيص لا يعني أن الذكاء الاصطناعي يعرف كل ظروفك أو أن تقييمه معصوم من الخطأ.",
                "المدرّس المباشر والمدرّب الفوري والقصص وحلقة اليوم وأخبار اليوم وتقييم النطق كلها منشأة بالذكاء الاصطناعي، وكذلك الأصوات الطبيعية. كُتبت المكتبة والمسارات بمساعدته ثم روجعت. المدرّس ليس معلّمًا بشريًا، ولا تشارك معه معلومات حساسة لا تحتاجها في التعلّم."
            ]),
            .init(title: "الرصيد اليومي والحدود", paragraphs: [
                "لميزات الذكاء الاصطناعي والمكالمات المباشرة رصيد يومي لكل متعلّم وحد إجمالي للخدمة، وللمكالمة الواحدة حد زمني. عند انتهاء الرصيد تتوقف هذه الميزات حتى منتصف الليل بتوقيت الرياض، وتبقى الدروس والمراجعة والألعاب والتدريب المحلي متاحة.",
                "قد نعدّل الرصيد أو تكلفة كل ميزة لحماية الخدمة، دون أن يؤثر ذلك في تقدّمك المحفوظ."
            ]),
            .init(title: "الاختبارات التجريبية والتقديرات", paragraphs: [
                "الاختبار التجريبي الكامل وBand المعروض وتقدير مستوى CEFR في «مهاراتي» تقديرات تدريبية مبنية على مواد EnglishNova الأصلية. ليست نتائج رسمية من IELTS أو أي جهة اختبار، وEnglishNova لا يمثل تلك الجهات. نماذج STEP كتبناها للتدريب على شكل الاختبار وليست أسئلة سابقة.",
                "شهادة المستوى تثبت أنك أتممت دروسه داخل التطبيق. ليست اختبارًا رسميًا ولا اعتمادًا أكاديميًا، ويجب أن تحمل اسمك أنت.",
                "النقاط والسلسلة وحماية السلسلة والدوري الأسبوعي أدوات تحفيز داخل التطبيق، وليست لها قيمة مالية ولا يمكن تحويلها. التلاعب بالنقاط أو استخدام اسم عرض مسيء قد يؤدي إلى إزالتك من الدوري أو المجموعات."
            ]),
            .init(title: "حسابك", paragraphs: [
                "أنت مسؤول عن المحافظة على سرية بيانات الدخول إلى حسابك وعن استخدام بريد تملكه أو يحق لك استخدامه.",
                "يجوز لك استخدام التطبيق دون حساب في الوظائف المحلية المتاحة. تحتاج بعض ميزات المزامنة والذكاء الاصطناعي عبر الإنترنت إلى تسجيل الدخول."
            ]),
            .init(title: "الاستخدام المقبول", paragraphs: [
                "لا تستخدم الخدمة لمحاولة تعطيل الخادم، تجاوز حدود الاستخدام، الوصول إلى حسابات الآخرين، استخراج مفاتيح أو أسرار الخدمة، أو إرسال محتوى يخالف القانون. ولا تستخدم المكالمة المباشرة لغير التعلّم أو لمحاولة دفع المدرّس إلى محتوى مسيء.",
                "يجوز تقييد الوصول إلى الميزات المتصلة بالإنترنت عند إساءة الاستخدام أو عند الحاجة لحماية الخدمة والمستخدمين."
            ]),
            .init(title: "المحتوى والحقوق", paragraphs: [
                "محتوى EnglishNova التعليمي والواجهة والبرمجيات محمية بالحقوق التي تنطبق عليها. استخدام التطبيق لا ينقل إليك ملكية هذه المواد.",
                "تبقى النصوص التي تكتبها أو تستوردها مملوكة لأصحابها، ولا تستورد إلا ما يحق لك استخدامه، مع السماح بمعالجتها بالقدر اللازم لتقديم الوظيفة التي طلبتها وفق سياسة الخصوصية."
            ]),
            .init(title: "توفر الخدمة", paragraphs: [
                "قد تعمل بعض الوظائف دون إنترنت، بينما تعتمد وظائف أخرى على خادم EnglishNova أو خدمات خارجية. قد تتوقف ميزة متصلة مؤقتًا بسبب الصيانة أو الشبكة أو مزود الخدمة.",
                "قد تتغير الميزات أو حدود الاستخدام مع تطوير التطبيق، مع السعي إلى عدم إفساد تقدّمك المحفوظ."
            ]),
            .init(title: "إنهاء الحساب", paragraphs: [
                "يمكنك تسجيل الخروج أو حذف حسابك من داخل التطبيق. حذف الحساب إجراء نهائي بالنسبة إلى البيانات المخزنة على الخادم ولا يمكن الاعتماد على استعادتها بعد الحذف."
            ]),
            .init(title: "التغييرات", paragraphs: [
                "قد تتغير هذه الشروط عند إضافة وظائف جديدة أو تعديل طريقة تشغيل الخدمة. سيُحدّث تاريخ المراجعة عند إجراء تغيير جوهري على النص."
            ]),
            .init(title: "تواصل معنا", paragraphs: [
                "للأسئلة المتعلقة بهذه الشروط، تواصل عبر ubdallahalrashdee@gmail.com أو @x_Abdulla0 على X."
            ])
        ]
    }

    private var englishTermsSections: [LegalSection] {
        [
            .init(title: "Purpose", paragraphs: [
                "EnglishNova is an educational tool for learning and practicing English. It does not guarantee a particular IELTS, STEP, academic, or employment outcome.",
                "In-app level estimates and scores are learning indicators, not official CEFR certifications."
            ]),
            .init(title: "Artificial intelligence", paragraphs: [
                "Some features may contain AI-generated responses. They can be inaccurate or incomplete and should not be your only source for an important decision or information that requires specialist verification.",
                "Personalisation uses available learning data but does not mean the AI knows every circumstance or that its evaluation is error-free.",
                "The live tutor, the instant coach, stories, the daily episode, daily news and pronunciation assessment are all AI-generated, and so are the natural voices. The library and tracks were written with its help and then reviewed. The tutor is not a human teacher; don't share sensitive information you don't need for learning."
            ]),
            .init(title: "Daily allowance and limits", paragraphs: [
                "AI features and live calls have a daily allowance per learner and an overall service limit, and each call has a time limit. When the allowance runs out, these features pause until midnight Riyadh time; lessons, review, games and offline practice stay available.",
                "We may adjust the allowance or the cost of each feature to protect the service, without affecting your saved progress."
            ]),
            .init(title: "Mock tests and estimates", paragraphs: [
                "The full mock test, its band and the CEFR estimate in My skills are practice estimates built on EnglishNova's original material. They are not official results from IELTS or any testing body, and EnglishNova does not represent those bodies. The STEP forms were written by us to practise the format and are not past questions.",
                "A level certificate shows you completed its lessons in the app. It is not an official test or an academic accreditation, and it must carry your own name.",
                "Points, streaks, streak freezes and the weekly league are in-app motivation tools with no monetary value and cannot be exchanged. Manipulating points or using an offensive display name may lead to removal from the league or groups."
            ]),
            .init(title: "Your account", paragraphs: [
                "You are responsible for protecting your sign-in credentials and using an email address you own or are authorized to use.",
                "Some local features can be used without an account. Online sync and some server AI features require sign-in."
            ]),
            .init(title: "Acceptable use", paragraphs: [
                "Do not use the service to disrupt the server, bypass usage limits, access other accounts, extract service secrets, or send content that violates applicable law. Don't use live calls for anything other than learning or to push the tutor towards abusive content.",
                "Online access may be restricted when needed to address abuse or protect the service and its users."
            ]),
            .init(title: "Content and rights", paragraphs: [
                "EnglishNova educational content, interface, and software remain subject to their applicable rights. Using the app does not transfer ownership of those materials to you.",
                "You retain ownership of text you create; import only texts you have the right to use, while allowing it to be processed as needed to provide the feature you requested under the Privacy Policy."
            ]),
            .init(title: "Availability", paragraphs: [
                "Some features work offline while others depend on the EnglishNova server or third-party services. Connected features may be temporarily unavailable because of maintenance, networking, or provider outages.",
                "Features and usage limits may change as the app evolves."
            ]),
            .init(title: "Account termination", paragraphs: [
                "You can sign out or delete your account in the app. Server-side account deletion is intended to be final, and you should not rely on deleted synced data being recoverable."
            ]),
            .init(title: "Changes", paragraphs: [
                "These terms may be updated when features or service operation change. The revision date will be updated for material changes to this text."
            ]),
            .init(title: "Contact", paragraphs: [
                "Questions about these terms can be sent to ubdallahalrashdee@gmail.com or @x_Abdulla0 on X."
            ])
        ]
    }
}

struct AccessibilityStatementView: View {
    var body: some View {
        LegalDocumentView(
            title: L("بيان الوصولية"),
            updated: LE("آخر تحديث: 31 ديسمبر 2026 (الإصدار 3.3)", "Last updated: December 31, 2026 (version 3.3)"),
            intro: LE("نريد أن يتعلّم الجميع الإنجليزية في EnglishNova، ومنهم من يستخدم VoiceOver أو التحكم بالمفاتيح أو الخط الكبير. نسعى إلى مطابقة إرشادات WCAG 2.2 بمستوى AA وإرشادات Apple للوصولية، ونصلح ما يُبلَّغ عنه بأولوية.",
                      "We want everyone to learn English with EnglishNova, including people who use VoiceOver, Switch Control or large text. We aim to meet WCAG 2.2 Level AA and Apple's accessibility guidelines, and we fix reported issues as a priority."),
            sections: sections
        )
    }

    private var sections: [LegalSection] {
        [
            .init(title: "VoiceOver", paragraphs: [
                LE("كل الأزرار والعناصر لها أسماء واضحة، والعناوين معلّمة لتتنقل بينها بالدوّار. الرسوم الزخرفية مخفية عن قارئ الشاشة.",
                   "Every button and control has a clear name, and headings are marked so you can move between them with the rotor. Decorative images are hidden from the screen reader."),
                LE("النقر المزدوج بإصبعين (Magic Tap) يعيد صوت السؤال في الدروس، ويبدأ التسجيل أو يوقفه في مدرّب النطق.",
                   "A two-finger double-tap (Magic Tap) replays the question audio in lessons and starts or stops recording in the pronunciation coach."),
                LE("إيماءة الرجوع (حرف Z بإصبعين) تسأل قبل الخروج من درس أو اختبار. ومكانك في الدرس محفوظ.",
                   "The escape gesture (two-finger Z) asks before leaving a lesson or test so answers aren't lost."),
                LE("تُعلن نتيجة كل إجابة تلقائيًا مع الإجابة الصحيحة وشرحها، وتُعلن بداية جولة التصحيح، والوقت المتبقي في الاختبار عند 10 و5 ودقيقة واحدة.",
                   "Each answer's result is announced automatically with the correct answer and explanation, as are the start of the correction round and the time left in a test at 10, 5 and 1 minutes."),
                LE("زر واحد يقود يومك من خطوة إلى أخرى دون قوائم. أعلى كل خطوة مكانها وسببها، ويُعلَن انتهاؤها، ويظهر زر «التالي» في المكان نفسه أسفل الشاشة. وكل خطوة أو درس يُقرأ كعنصر واحد يذكر الاسم والحالة والمدة.",
                   "One button leads your day from step to step without menus. Each step begins with its place and its reason, its end is announced, and the Next button is always in the same place at the bottom. Every step or lesson is read as one element with its name, state and duration.")
            ]),
            .init(title: LE("بلا سحب ولا لون وحده", "No dragging, not colour alone"), paragraphs: [
                LE("لا يحتاج أي تمرين إلى السحب الدقيق. تمرين التوصيل يعمل بقائمة معانٍ بجانب كل كلمة، وترتيب الكلمات بأزرار.",
                   "No exercise needs precise dragging. Matching uses a menu of meanings next to each word, and word ordering uses buttons."),
                LE("الصح والخطأ لا يُعرفان باللون وحده: توجد دائمًا أيقونة ونص، والنتائج مكتوبة بالأرقام.",
                   "Right and wrong are never shown by colour alone: there is always an icon and text, and results are written as numbers.")
            ]),
            .init(title: LE("الخط والحركة", "Text size and motion"), paragraphs: [
                LE("يدعم التطبيق أحجام الخط الديناميكية حتى أحجام الوصولية الكبيرة. الشرائح والخطوات تترتب فوق بعضها بدل أن تُقصّ.",
                   "The app supports Dynamic Type up to the largest accessibility sizes. Chips and steps stack instead of being cut off."),
                LE("مع «تقليل الحركة» تظهر الاحتفالات والانتقالات بلا حركة.",
                   "With Reduce Motion on, celebrations and transitions appear without movement."),
                LE("الأزرار بارتفاع 44 نقطة على الأقل، وأغلبها 52 نقطة.",
                   "Buttons are at least 44 points tall, most are 52.")
            ]),
            .init(title: LE("الصوت والكلام", "Audio and speech"), paragraphs: [
                LE("يمكن الإجابة بالكتابة أو بالصوت في أغلب التمارين، ويمكن إعادة أي صوت متى شئت.",
                   "Most exercises accept typed or spoken answers, and any audio can be replayed at any time."),
                LE("«محادثة بدون لمس» تتيح محادثة صوتية كاملة دون لمس الشاشة: يستمع التطبيق بعد أن ينتهي الطرف الآخر ويتوقف عند الصمت.",
                   "Hands-free conversation allows a full spoken conversation without touching the screen: the app listens after your partner speaks and stops on silence."),
                LE("«الدرس بلا لمس» درس كامل بالصوت وحده: تسمع وتجيب ويُصحَّح لك دون شاشة. و«الدروس الصوتية» تعمل والهاتف مقفل وتتحكم فيها بزر السماعة.",
                   "A hands-free lesson works by voice alone: you listen, answer and are corrected without the screen. Audio lessons play with the phone locked and follow your earphone button."),
                LE("النص الإنجليزي معلّم بلغته في كل الشاشات، فيقرؤه VoiceOver بصوت إنجليزي ويصل إلى سطر برايل صحيحًا. ويشرح مسار خاص اختصارات برايل الإنجليزي.",
                   "English text is marked as English on every screen, so VoiceOver reads it with an English voice and braille displays show it correctly. A track explains English braille contractions."),
                LE("المكالمة مع المدرّس المباشر صوتية بالكامل: زر واحد للبدء وآخر للإنهاء، وزر لكتم الميكروفون، وتُعلن حالة المكالمة (يتصل، يستمع، يتحدث) لقارئ الشاشة. إذا لم يُسمح بالميكروفون تعمل المكالمة للاستماع مع إمكانية الكتابة.",
                   "Live tutor calls are fully spoken: one button to start, one to end and one to mute, and the call state (connecting, listening, speaking) is announced to the screen reader. Without microphone permission the call still works for listening, and you can type."),
                LE("في الألعاب والقصص تُقرأ كل جولة بصوت طبيعي، وإذا تأخر الصوت يُستخدم صوت الجهاز فورًا حتى لا تنتظر. يمكن اختيار تعليمات بالعربية.",
                   "In games and stories each round is read in a natural voice; if it is slow, the device voice is used at once so you never wait. Instructions can be in Arabic."),
                LE("يمكنك اختيار صوت أوضح وتغيير سرعة النطق من «الإعدادات ثم الصوت»، وإيقاف نغمات الواجهة والاهتزاز من «إعدادات متقدمة». النغمات لا توقف الموسيقى أو الأصوات الأخرى على جهازك.",
                   "You can choose a clearer voice and change speech speed in Settings › Natural voices, and turn off interface sounds and haptics. Interface tones never stop music or other audio on your device."),
                LE("الاختبار التجريبي يقدّم وقتًا إضافيًا بنسبة 25٪، وهو ترتيب شائع لذوي الإعاقة في الاختبارات الرسمية.",
                   "The mock test offers 25% extra time, a common access arrangement in official exams.")
            ]),
            .init(title: LE("حدود معروفة", "Known limitations"), paragraphs: [
                LE("تقييم النطق تقدير تعليمي، وقد يتأثر بالضوضاء أو اللكنة أو نوع الميكروفون.",
                   "Pronunciation scoring is an educational estimate and can be affected by noise, accent or the microphone."),
                LE("في الدرس بلا لمس قد يحتاج الميكروفون إلى أن يكون الهاتف غير مقفل.",
                   "In a hands-free lesson the phone may need to stay unlocked for the microphone to work."),
                LE("قراءة النص من الصور تعتمد على وضوح الصورة والإضاءة، لذا راجع النص المقروء قبل طلب الشرح.",
                   "Reading text from photos depends on image clarity and light, so check the recognized text before asking for an explanation."),
                LE("الأصوات الاصطناعية ليست بديلًا كاملًا عن المتحدثين البشر في تدريب الاستماع.",
                   "Synthetic voices are not a full substitute for human speakers in listening practice."),
                LE("في هذا الإصدار، بعض الشاشات القديمة في قسم المراجع لم تُراجع بالكامل بعد للأحجام الكبيرة جدًا.",
                   "In this version, a few older reference screens have not yet been fully reviewed at the very largest text sizes.")
            ]),
            .init(title: LE("أبلغنا", "Tell us"), paragraphs: [
                LE("إذا وجدت عنصرًا يصعب استخدامه، راسلنا على ubdallahalrashdee@gmail.com أو @x_Abdulla0 على X، واذكر الشاشة وما كنت تحاول فعله والتقنية المساعدة التي تستخدمها.",
                   "If something is hard to use, email ubdallahalrashdee@gmail.com or message @x_Abdulla0 on X, telling us the screen, what you were trying to do and the assistive technology you use."),
                LE("أسرع طريقة: «الإعدادات ثم الدليل والمساعدة ثم التشخيص والدعم» ثم «أرسل تقرير التشخيص»، وأرسل لنا رمز التقرير. يصلنا ما حدث تقنيًا دون إجاباتك أو كلامك.",
                   "Fastest: Settings › Diagnostics and support › Send the diagnostics report, then send us the report code. It tells us what happened technically, never your answers or speech.")
            ])
        ]
    }
}
