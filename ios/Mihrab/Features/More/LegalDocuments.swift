import SwiftUI

/// The privacy policy and terms of use, in Arabic and English. They describe exactly what the
/// app and its server do; change them together with the code. Other interface languages show
/// the English text (the Arabic and English texts are the reference versions).
enum LegalDocument: String, Identifiable {
    case privacy, terms
    var id: String { rawValue }

    static let updated = "2026-12-11"

    struct Section: Identifiable { let id = UUID(); let title: String; let body: [String] }

    var titleKey: LocalizedStringKey { self == .privacy ? "legal.privacy.title" : "legal.terms.title" }

    var sections: [Section] {
        L10n.isArabic ? (self == .privacy ? Self.privacyAr : Self.termsAr) : (self == .privacy ? Self.privacyEn : Self.termsEn)
    }

    // MARK: Privacy — Arabic

    static let privacyAr: [Section] = [
        Section(title: "باختصار", body: [
            "محراب يعمل على جهازك ودون اتصال. لا حسابات، ولا إعلانات، ولا تتبّع بين التطبيقات، ولا بيع لأي بيانات.",
            "موقعك ومواقيتك وقراءتك وتسبيحك وسجلاتك تبقى على جهازك. لا يُرسل إلى المطور إلا ثلاثة أشياء موضّحة أدناه: إحصاءات مجهولة يمكنك إيقافها، وتقارير الأعطال من النظام حين تكون الإحصاءات مفعّلة، وتقرير التشخيص إذا ضغطت أنت زر الإرسال.",
        ]),
        Section(title: "ما يبقى على جهازك فقط", body: [
            "الموقع: يُستخدم لحساب المواقيت واتجاه القبلة على الجهاز نفسه. لا تُرسل الإحداثيات إلى أي خادم.",
            "سجل الصلوات والصيام وقراءة القرآن والمسبحة والعلامات وخطط الختمة والإعدادات: تُحفظ على الجهاز، وتُزامن عبر حسابك الخاص في iCloud فقط إذا فعّلت المزامنة، ولا يطّلع المطور عليها.",
            "ما تكتبه في الذكر الخاص أو ملاحظاتك لا يُرسل إلى أحد.",
        ]),
        Section(title: "الإحصاءات المجهولة (يمكن إيقافها)", body: [
            "لتحسين التطبيق يُرسل مرة واحدة في اليوم على الأكثر ملخص مجهول الهوية يتضمن: معرّفًا عشوائيًا يُنشأ على جهازك ولا يرتبط بك ولا بحساب Apple، وعدد مرات استخدام كل ميزة في ذلك اليوم (مثل فتح الشاشات وتشغيل التلاوة وعدد التسبيحات دون نصها)، وإصدار التطبيق وإصدار iOS وطراز الجهاز، ولغة التطبيق، ورمز دولة المدينة المختارة فقط، وبعض الإعدادات (طريقة الحساب، والمذهب في العصر، والمظهر، والقارئ، وصوت الأذان)، وحالة إعدادات سهولة الوصول (مثل تشغيل VoiceOver أو تكبير الخط).",
            "لا يُرسل أبدًا: الإحداثيات أو اسم المدينة، أو ما تقرؤه، أو نص الأذكار، أو أسئلتك للمساعد، أو أي شيء تكتبه.",
            "على الخادم يُستبدل المعرّف العشوائي ببصمة مشفّرة لا يمكن عكسها، وتُحفظ البيانات أرقامًا يومية مجمّعة فقط (مثل عدد الأجهزة النشطة واستخدام كل ميزة)، دون سجل تفصيلي لما فعلته.",
            "يمكنك إيقافها في أي وقت من: المزيد ← الإعدادات ← الخصوصية. عند الإيقاف لا يُجمع شيء ولا يُرسل.",
        ]),
        Section(title: "تقارير الأعطال", body: [
            "يقدّم نظام iOS للتطبيق تقارير تقنية عن الأعطال والتجمّد واستهلاك الموارد. تُحفظ على جهازك لتظهر في تقرير التشخيص، وتُرسل إلى المطور إذا كانت الإحصاءات المجهولة مفعّلة. لا تحتوي على بياناتك الشخصية.",
        ]),
        Section(title: "تقرير التشخيص (فقط حين ترسله)", body: [
            "في صفحة «التشخيص والدعم» يمكنك إنشاء تقرير يساعد المطور على معرفة سبب المشكلة. لا يُرسل إلا إذا ضغطت «إرسال إلى المطور»، ويمكنك بدلًا من ذلك مشاركته ملفًا بنفسك، وقراءة محتواه كاملًا قبل الإرسال.",
            "يتضمن التقرير: إصدار التطبيق والنظام وطراز الجهاز ولغته ومنطقته الزمنية، وإعدادات الحساب، واسم المدينة مع إحداثيات مقرّبة إلى نحو كيلومتر (لأن أخطاء المواقيت تعتمد على الموقع)، ومواقيت اليوم، وحالة أذونات الموقع والإشعارات وعدد الإشعارات المجدولة وأوقاتها، وحالة محتوى القرآن والترجمات والتلاوات، ونتيجة الاتصال بالخادم، ومساحة التخزين، وإعدادات سهولة الوصول، وتقارير الأعطال، وسجلًا تقنيًا بأحداث التطبيق، وملاحظتك إن كتبتها.",
            "يُحفظ التقرير على الخادم برقم مرجعي (مثل MH-4F2A91) لمدة ٩٠ يومًا ثم يُحذف، ولا يطّلع عليه إلا المطور. يمكنك طلب حذفه قبل ذلك بذكر رقمه.",
        ]),
        Section(title: "المساعد", body: [
            "إذا استخدمت المساعد يُرسل سؤالك إلى خادم محراب، ويعالجه مزوّد خدمة ذكاء اصطناعي لتوليد الشرح. لا يحفظ خادمنا الأسئلة. لا تكتب في السؤال معلومات شخصية.",
            "يستخدم المساعد رمزًا مجهولًا يُحفظ في سلسلة المفاتيح على جهازك لحدود الاستخدام فقط، ولا يرتبط بهويتك.",
        ]),
        Section(title: "الاتصالات بالخادم وبمواقع أخرى", body: [
            "يتصل التطبيق بخادم محراب لجلب الإعدادات والإعلانات وقائمة القرّاء. لحماية الخادم من الإساءة تُستخدم بصمة مشفّرة لعنوان الشبكة في الذاكرة المؤقتة فقط ولمدة قصيرة، ولا تُحفظ في قاعدة البيانات.",
            "عند تشغيل التلاوة أو تنزيلها يتصل جهازك مباشرة بمواقع التلاوات (everyayah.com وmirrors.quranicaudio.com)، وعند تنزيل الترجمات والتفاسير يتصل بموقع QuranEnc.com. هذه المواقع ترى عنوان شبكتك كأي موقع تزوره، وتخضع لسياساتها الخاصة.",
            "يُستضاف خادم محراب لدى مزوّد استضافة سحابية، وتتم كل الاتصالات عبر HTTPS المشفّر.",
        ]),
        Section(title: "مدة الحفظ", body: [
            "الإحصاءات: أرقام يومية مجمّعة، مع بصمة الجهاز المجهولة وتاريخ أول وآخر استخدام فقط.",
            "تقارير التشخيص: ٩٠ يومًا.",
            "أسئلة المساعد: لا تُحفظ لدينا.",
        ]),
        Section(title: "خياراتك وحقوقك", body: [
            "إيقاف الإحصاءات: المزيد ← الإعدادات ← الخصوصية.",
            "حذف كل بياناتك من الجهاز وإعادة تعيين المعرّف العشوائي: المزيد ← الإعدادات ← «حذف كل البيانات».",
            "تصدير بياناتك: المزيد ← الإعدادات ← «تصدير بياناتي».",
            "طلب حذف تقرير تشخيص أرسلته: راسل المطور بالبريد واذكر رقم التقرير، أو أرسل تقريرًا جديدًا واذكره في الملاحظة.",
            "إلغاء أذونات الموقع أو الإشعارات في أي وقت من إعدادات iOS.",
        ]),
        Section(title: "الأطفال والأمان والتغييرات", body: [
            "التطبيق مناسب لجميع الأعمار ولا يطلب أي بيانات شخصية من أي مستخدم.",
            "نحمي البيانات بالتشفير أثناء النقل، والتحقق من توقيع المحتوى، وحفظ الرموز في سلسلة مفاتيح الجهاز.",
            "إذا تغيّرت هذه السياسة نحدّث هذه الصفحة وتاريخها، ونعلن عن التغييرات المهمة داخل التطبيق.",
            "للتواصل أو الاستفسار أو طلب حذف بيانات: راسل المطور على ubdallahalrashdee@gmail.com، أو أرسل تقريرًا من صفحة «التشخيص والدعم» داخل التطبيق.",
        ]),
    ]

    // MARK: Privacy — English

    static let privacyEn: [Section] = [
        Section(title: "In short", body: [
            "Mihrab works on your device and offline. No accounts, no ads, no cross-app tracking, no selling of any data.",
            "Your location, prayer times, reading, dhikr and logs stay on your device. Only three things ever reach the developer, explained below: anonymous statistics you can turn off, system crash reports while statistics are on, and a diagnostic report if you press Send.",
        ]),
        Section(title: "What stays on your device only", body: [
            "Location: used to calculate prayer times and the Qibla on the device itself. Coordinates are never sent to any server.",
            "Prayer, fasting, Quran and dhikr logs, bookmarks, khatma plans and settings are stored on the device, synced through your own private iCloud only if you turn sync on, and never seen by the developer.",
            "Text you type for a custom dhikr or a note is not sent anywhere.",
        ]),
        Section(title: "Anonymous statistics (can be turned off)", body: [
            "To improve the app, an anonymous summary is sent at most once a day: a random ID created on your device that is not linked to you or your Apple account; how often each feature was used that day (screens opened, recitations played, number of dhikr counts without their text); the app and iOS versions and device model; the app language; the country code of the chosen city only; a few settings (calculation method, Asr school, appearance, reciter, adhan sound); and accessibility switches (such as VoiceOver or larger text).",
            "Never sent: coordinates or city name, what you read, dhikr text, assistant questions, or anything you type.",
            "On the server the random ID is replaced by an irreversible encrypted digest, and data is kept only as daily totals (such as active devices and use of each feature), with no detailed record of what you did.",
            "Turn it off at any time in More › Settings › Privacy. While off, nothing is collected or sent.",
        ]),
        Section(title: "Crash reports", body: [
            "iOS gives the app technical reports about crashes, hangs and resource use. They are kept on your device for the diagnostic report and sent to the developer while anonymous statistics are on. They contain no personal data.",
        ]),
        Section(title: "Diagnostic report (only when you send it)", body: [
            "On the Diagnostics & Support page you can create a report that helps the developer find the cause of a problem. It is sent only if you tap Send to developer; you can instead share it as a file yourself and read all of it before sending.",
            "It contains: app and iOS versions, device model, language and time zone; calculation settings; the city name with coordinates rounded to about one kilometre (prayer-time problems depend on location); today's times; location and notification permissions with the number and times of scheduled alerts; the state of the Quran content, translations and recitations; the server connection result; free storage; accessibility settings; crash reports; a technical log of app events; and your note if you write one.",
            "The report is stored on the server under a reference (such as MH-4F2A91) for 90 days and then deleted, and only the developer can see it. You can ask for earlier deletion by quoting the reference.",
        ]),
        Section(title: "The assistant", body: [
            "If you use the assistant, your question is sent to the Mihrab server and processed by an AI service provider to generate the explanation. Our server does not store questions. Do not include personal information in a question.",
            "The assistant uses an anonymous token kept in your device's Keychain only for usage limits; it is not linked to your identity.",
        ]),
        Section(title: "Connections to the server and other sites", body: [
            "The app contacts the Mihrab server for settings, announcements and the reciter list. To protect the server from abuse, an encrypted digest of the network address is kept briefly in memory only and is not written to any database.",
            "When you play or download recitations your device connects directly to the recitation sites (everyayah.com and mirrors.quranicaudio.com), and when you download translations or tafsir, to QuranEnc.com. Like any website, they see your network address and follow their own policies.",
            "The Mihrab server is hosted with a cloud hosting provider, and every connection uses encrypted HTTPS.",
        ]),
        Section(title: "How long data is kept", body: [
            "Statistics: daily totals, plus only the anonymous device digest with its first and last day of use.",
            "Diagnostic reports: 90 days.",
            "Assistant questions: not kept by us.",
        ]),
        Section(title: "Your choices and rights", body: [
            "Turn statistics off: More › Settings › Privacy.",
            "Erase all your data on the device and reset the random ID: More › Settings › Erase all data.",
            "Export your data: More › Settings › Export my data.",
            "Ask to delete a diagnostic report you sent: email the developer with its reference, or send a new report and quote it in the note.",
            "Withdraw location or notification permission at any time in iOS Settings.",
        ]),
        Section(title: "Children, security and changes", body: [
            "The app is suitable for all ages and asks no one for personal data.",
            "Data is protected with encryption in transit, signed content checks and tokens kept in the device Keychain.",
            "If this policy changes we update this page and its date, and announce important changes in the app.",
            "Contact, questions or deletion requests: email the developer at ubdallahalrashdee@gmail.com, or send a report from the Diagnostics & Support page in the app.",
        ]),
    ]

    // MARK: Terms — Arabic

    static let termsAr: [Section] = [
        Section(title: "القبول", body: [
            "باستخدامك تطبيق محراب توافق على هذه الشروط وعلى سياسة الخصوصية. إن لم توافق فلا تستخدم التطبيق.",
        ]),
        Section(title: "الخدمة", body: [
            "محراب تطبيق مجاني للعبادة: مواقيت الصلاة والأذان، والقبلة، والمصحف والتلاوة والترجمات، والأذكار والأدعية والمسبحة، والتقويم الهجري ورمضان والزكاة، والمساعد. معظم الميزات تعمل دون اتصال.",
            "قد نضيف ميزات أو نعدّلها أو نوقفها، وقد تتوقف الخدمات المعتمدة على الخادم مؤقتًا للصيانة.",
        ]),
        Section(title: "دقة المحتوى الديني والحسابات", body: [
            "نص القرآن مأخوذ من مشروع تنزيل ويُتحقق منه آيةً آية قبل الاستخدام. الأذكار والأدعية مأخوذة من مصادرها المذكورة تحت كل ذكر، وهي في طور المراجعة الشرعية المتخصصة.",
            "مواقيت الصلاة حسابات فلكية وفق الطريقة التي تختارها، وقد تختلف دقائق عن تقويم مسجدك أو الجهة الرسمية في بلدك، فارجع إليهم عند الاختلاف. التاريخ الهجري تقديري وقد يختلف عن الرؤية الرسمية، ويمكنك تعديله يومًا أو يومين.",
            "اتجاه القبلة يعتمد على حساسات جهازك، وقد يتأثر بالمعادن والمغناطيس القريب. استخدم التنبيه بالتشويش ومعايرة البوصلة، وتحقّق في المساجد عند الإمكان.",
        ]),
        Section(title: "المساعد ليس مفتيًا", body: [
            "شرح المساعد مولَّد آليًا وقد يخطئ، وليس فتوى ولا بديلًا عن أهل العلم. الآيات تُعرض من المصحف المحفوظ في جهازك، ولا يُعرض منها إلا ما طابق رقمه ولفظه. في المسائل الشخصية والخلافية ارجع إلى عالم أو جهة إفتاء موثوقة.",
        ]),
        Section(title: "التلاوات والمحتوى الخارجي", body: [
            "التلاوات تُشغَّل من مواقع خارجية، وحقوقها لأصحابها، ولا نضمن توفرها الدائم. الترجمات والتفاسير من QuranEnc.com بحقوق ناشريها، وتُعرض كما هي مع ذكر مصدرها.",
            "تسجيلات الأذان المضمّنة تسجيلات حرّة الترخيص من ويكيميديا كومنز، ومصادرها في صفحة المصادر.",
        ]),
        Section(title: "الاستخدام المقبول", body: [
            "لا تستخدم التطبيق أو خادمه بطريقة تضر بالخدمة أو بغيرك: لا إرسال آلي مكثف، ولا محاولة اختراق، ولا استخدام المساعد لإنتاج محتوى مسيء أو مضلل.",
        ]),
        Section(title: "الملكية الفكرية والتراخيص", body: [
            "تصميم التطبيق وشيفرته ورسومه ملك لمطوّره. المحتوى الديني ملك لأصحابه وفق تراخيصهم: نص تنزيل (CC BY 3.0)، وخط أميري قرآن (SIL OFL 1.1)، وموسوعة الأحاديث HadeethEnc، وQuranEnc، وتسجيلات الأذان (CC0 وCC BY-SA 4.0). التفاصيل في صفحة المصادر.",
        ]),
        Section(title: "إخلاء المسؤولية", body: [
            "يُقدَّم التطبيق «كما هو». نبذل جهدنا في الدقة، لكن لا نضمن خلوه من الأخطاء أو استمراره دون انقطاع. في حدود ما يسمح به النظام، لا يتحمل المطور مسؤولية أي ضرر ناتج عن الاعتماد على المواقيت أو الاتجاه أو المحتوى دون التحقق.",
        ]),
        Section(title: "التغييرات والتواصل", body: [
            "قد نحدّث هذه الشروط، ونعلن التغييرات المهمة داخل التطبيق. استمرارك في الاستخدام بعد التحديث موافقة عليه.",
            "للتواصل: ubdallahalrashdee@gmail.com، أو صفحة «التشخيص والدعم» داخل التطبيق.",
        ]),
    ]

    // MARK: Terms — English

    static let termsEn: [Section] = [
        Section(title: "Acceptance", body: [
            "By using Mihrab you agree to these terms and to the privacy policy. If you do not agree, do not use the app.",
        ]),
        Section(title: "The service", body: [
            "Mihrab is a free worship app: prayer times and adhan, Qibla, the mushaf with recitation and translations, adhkar, duas and the misbaha, the Hijri calendar, Ramadan, zakat, and the assistant. Most features work offline.",
            "We may add, change or stop features, and server-based services may pause for maintenance.",
        ]),
        Section(title: "Accuracy of religious content and calculations", body: [
            "The Quran text comes from the Tanzil project and is verified ayah by ayah before use. Adhkar and duas come from the sources cited under each one and are under specialist religious review.",
            "Prayer times are astronomical calculations by the method you choose and may differ by minutes from your mosque or official timetable; follow them when they differ. The Hijri date is an estimate and may differ from official sighting; you can adjust it by a day or two.",
            "The Qibla direction depends on your device's sensors and can be affected by nearby metal or magnets. Use the interference warning and calibration, and check in mosques where you can.",
        ]),
        Section(title: "The assistant is not a mufti", body: [
            "The assistant's explanation is generated and can be wrong; it is not a fatwa or a substitute for scholars. Verses are shown from the mushaf on your device, and only when their number and words match. For personal or disputed matters, ask a scholar or a trusted fatwa body.",
        ]),
        Section(title: "Recitations and outside content", body: [
            "Recitations play from outside sites; their rights belong to their owners and we cannot guarantee they remain available. Translations and tafsir come from QuranEnc.com under their publishers' rights and are shown unchanged with their source.",
            "The bundled adhan recordings are freely licensed recordings from Wikimedia Commons; their sources are on the Sources page.",
        ]),
        Section(title: "Acceptable use", body: [
            "Do not use the app or its server in ways that harm the service or others: no heavy automated requests, no attempts to break in, and no use of the assistant to produce offensive or misleading content.",
        ]),
        Section(title: "Intellectual property and licences", body: [
            "The app's design, code and artwork belong to its developer. Religious content belongs to its owners under their licences: the Tanzil text (CC BY 3.0), the Amiri Quran font (SIL OFL 1.1), HadeethEnc, QuranEnc and the adhan recordings (CC0 and CC BY-SA 4.0). Details are on the Sources page.",
        ]),
        Section(title: "Disclaimer", body: [
            "The app is provided as is. We work for accuracy but do not guarantee it is free of errors or uninterrupted. To the extent the law allows, the developer is not liable for harm from relying on times, direction or content without checking.",
        ]),
        Section(title: "Changes and contact", body: [
            "We may update these terms and will announce important changes in the app. Continuing to use the app after an update means you accept it.",
            "Contact: ubdallahalrashdee@gmail.com, or the Diagnostics & Support page in the app.",
        ]),
    ]
}

/// A legal document laid out as a readable page: illuminated title, dated, numbered sections.
struct LegalDocumentView: View {
    let document: LegalDocument

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(document.titleKey).font(Theme.display(30)).foregroundStyle(MihrabPalette.textPrimary)
                    Text(L10n.t("legal.updated", LegalDocument.updated)).font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                    if !L10n.isArabic && L10n.languageCode != "en" {
                        Text("legal.englishNotice").font(.caption).foregroundStyle(MihrabPalette.textSecondary)
                    }
                }
                OrnamentDivider()
                ForEach(Array(document.sections.enumerated()), id: \.element.id) { index, section in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            AyahRosette(number: index + 1, size: 28, tint: MihrabPalette.goldAdaptive, arabicDigits: L10n.isArabic)
                            Text(section.title).font(Theme.headline).foregroundStyle(MihrabPalette.textPrimary)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                        ForEach(section.body, id: \.self) { paragraph in
                            Text(paragraph)
                                .font(.body)
                                .lineSpacing(4)
                                .foregroundStyle(MihrabPalette.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(MihrabPalette.surface, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).strokeBorder(MihrabPalette.hairline, lineWidth: 0.75))
                }
            }
            .padding()
        }
        .environment(\.layoutDirection, L10n.isArabic ? .rightToLeft : .leftToRight)
        .mihrabScreen(.more)
        .navigationTitle(document.titleKey)
        .navigationBarTitleDisplayMode(.inline)
        .trackScreen("legal_\(document.rawValue)")
    }
}
