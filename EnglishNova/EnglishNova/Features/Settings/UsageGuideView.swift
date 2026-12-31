import SwiftUI

struct UsageGuideView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(LE(
                    "دليل عملي سريع لأهم مسارات EnglishNova. الرسومات مختصرة ومقروءة بالكامل بواسطة VoiceOver.",
                    "A practical guide to EnglishNova's main learning flows. Every visual is also fully described for VoiceOver."
                ))
                .font(.subheadline)
                .foregroundStyle(.secondary)

                ForEach(Self.sections) { section in
                    InfoCard(title: section.title, systemImage: section.icon, tint: section.tint) {
                        GuideFlow(steps: section.steps)

                        ForEach(section.points, id: \.self) { point in
                            Label(point, systemImage: "checkmark.circle.fill")
                                .font(.subheadline)
                                .labelStyle(.titleAndIcon)
                        }
                    }
                }
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .navigationTitle(L("دليل الاستخدام"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private struct GuideSection: Identifiable {
        let id = UUID()
        let title: String
        let icon: String
        let tint: Color
        let steps: [GuideStep]
        let points: [String]
    }

    private struct GuideStep: Identifiable {
        let id = UUID()
        let icon: String
        let title: String
    }

    private struct GuideFlow: View {
        let steps: [GuideStep]

        var body: some View {
            // Steps sit side by side, or stack when the text is large.
            ViewThatFits(in: .horizontal) {
                row
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                        Label("\(index + 1). \(step.title)", systemImage: step.icon)
                            .font(.subheadline.bold())
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(steps.map(\.title).joined(separator: Localizer.shared.isEnglish ? ", then " : "، ثم "))
            .padding(.vertical, 4)
        }

        private var row: some View {
            HStack(alignment: .top, spacing: 8) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                    VStack(spacing: 6) {
                        Image(systemName: step.icon)
                            .font(.title2)
                            .frame(width: 46, height: 46)
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                            .accessibilityHidden(true)
                        Text(step.title)
                            .font(.caption.bold())
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }
                    if index < steps.count - 1 {
                        Image(systemName: "arrow.forward")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                            .padding(.top, 16)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
    }

    private static var sections: [GuideSection] { [
        .init(
            title: LE("ابدأ في دقيقة", "Get started in a minute"),
            icon: "sparkles",
            tint: AppTheme.brand,
            steps: [
                .init(icon: "target", title: LE("هدفك", "Your goal")),
                .init(icon: "graduationcap.fill", title: LE("مستواك", "Your level")),
                .init(icon: "clock.fill", title: LE("وقتك اليومي", "Daily time"))
            ],
            points: [
                LE("عند أول تشغيل تختار هدفك ومستواك وكم دقيقة تريد يوميًا، ويمكنك تفعيل تذكير يومي.",
                   "On first launch you choose your goal, level and daily minutes, and can turn on a daily reminder."),
                LE("إذا لم تكن متأكدًا من مستواك، اختر الأقرب ثم أجرِ «اختبار تحديد المستوى» من تبويب التدريب.",
                   "If you're unsure of your level, pick the closest one, then take the placement test from the Practice tab."),
                LE("التطبيق خمسة تبويبات: «اليوم» لجلستك اليومية، و«المسار» لكل الدروس، و«المدرّس» للمكالمة والمدرّب والقصص، و«التدريب» للمهارات والألعاب والاختبارات، و«أنا» لمراجعتك وتقدّمك وإعداداتك.",
                   "The app has five tabs: Today for your daily session, Path for every lesson, Tutor for calls, the coach and stories, Practice for skills, games and tests, and Me for your review, progress and settings.")
            ]
        ),
        .init(
            title: LE("جلسة اليوم", "Today's session"),
            icon: "sun.max.fill",
            tint: AppTheme.warning,
            steps: [
                .init(icon: "rectangle.stack.fill", title: LE("مراجعة", "Review")),
                .init(icon: "play.fill", title: LE("درس", "Lesson")),
                .init(icon: "arrow.uturn.backward", title: LE("أخطاؤك", "Mistakes")),
                .init(icon: "scope", title: LE("تركيز اليوم", "Today's focus")),
                .init(icon: "waveform.and.mic", title: LE("تحدّث", "Speak"))
            ],
            points: [
                LE("«تركيز اليوم» خطوة تتغير كل يوم: يختارها التطبيق من أضعف مهاراتك في نتائجك الأخيرة، أو من كلمات توشك أن تنساها.",
                   "Today's focus is a step that changes daily: the app picks it from your weakest recent skill, or from words you are about to forget."),
                LE("زر «ابدأ الجلسة» يفتح الخطوة التالية مباشرة. الخطوة المنتهية تبقى ظاهرة بعلامة صح.",
                   "The Start session button opens the next step. Finished steps stay visible with a check mark."),
                LE("تحت الخطوات «خطة اليوم كاملة»: تملأ وقتك اليومي كله، حتى أربع ساعات، من كل محتوى التطبيق. المهارة الأضعف تأخذ وقتًا أكثر، والنصوص التي فيها كلماتك تأتي أولًا.",
                   "Under the steps is Today's full plan: it fills your whole daily time, up to four hours, from everything in the app. Weaker skills get more time, and texts that use your own words come first."),
                LE("تتغير الجلسة يوميًا بحسب ما حان وقت مراجعته وما أخطأت فيه. في الأيام الخفيفة تكون أقصر.",
                   "The session changes daily with what is due and what you missed. It is shorter on light days."),
                LE("البحث في «المسار» أو «التدريب» يبحث في كل محتوى التطبيق: الدروس والقواعد والمقالات والمواقف والمهمات والحلقات والكلمات. اكتب بالعربية أو الإنجليزية، والهمزات والتشكيل لا تؤثر.",
                   "Search in the Path or Practice tab looks through everything: lessons, rules, articles, conversations, missions, episodes and words. Type in Arabic or English; hamzas and vowel marks don't matter."),
                LE("«كلمة اليوم» تعطيك كلمة من مستواك مع مثال ونطق، ويمكنك إضافتها إلى مراجعتك.",
                   "Word of the day gives you a word from your level with an example and audio, and you can add it to your review."),
                LE("السلسلة تزيد كل يوم تدرس فيه. كل 7 أيام تربح «حماية سلسلة» تحفظها إذا فاتك يوم، وتحتفظ بحمايتين كحد أقصى.",
                   "Your streak grows each day you study. Every 7 days you earn a streak freeze that saves it if you miss a day; you can hold two.")
            ]
        ),
        .init(
            title: LE("المسار والدروس", "Path and lessons"),
            icon: "map.fill",
            tint: AppTheme.accentTeal,
            steps: [
                .init(icon: "map.fill", title: LE("اختر درسًا", "Pick a lesson")),
                .init(icon: "text.cursor", title: LE("أجب", "Answer")),
                .init(icon: "arrow.uturn.backward.circle", title: LE("جولة التصحيح", "Correction round")),
                .init(icon: "checkmark.seal.fill", title: LE("الملخص", "Summary"))
            ],
            points: [
                LE("في «المسار» ترى كل وحدة كطريق: مكتمل، ثم «ابدأ من هنا»، ثم ما لم يبدأ. كل الدروس مفتوحة.",
                   "Path shows each unit as a trail: done, then Start here, then not started. Every lesson stays open."),
                LE("يظهر أعلى الدرس «السؤال 3 من 20». بعد آخر سؤال تعود الأسئلة التي أخطأت فيها في «جولة التصحيح»، وهي لا تغيّر درجتك.",
                   "The top of a lesson shows Question 3 of 20. After the last one, items you missed return in a correction round that doesn't change your score."),
                LE("في كل درس تمارين من كلماته: التوصيل، وصح أو خطأ، واستمع واكتب، والإملاء، وفهم جملة كاملة بالسمع، والترجمة إلى الإنجليزية، وخمسة تمارين تتكلم فيها.",
                   "Each lesson adds exercises from its own words: matching, true or false, listen and type, dictation, understanding a full sentence by ear, translating into English, and five where you speak."),
                LE("درجة الدرس ليست نسبة الصحيح فقط؛ نوع المهمة ومستوى CEFR يؤثران في وزنها. الملخص يعرض كلمات الدرس وما صحّحته.",
                   "The lesson score isn't just percent correct; task type and CEFR level affect the weighting. The summary lists the lesson's words and what you fixed.")
            ]
        ),
        .init(
            title: LE("دورات من A1 إلى C1", "Courses from A1 to C1"),
            icon: "square.and.pencil",
            tint: AppTheme.brandSecondary,
            steps: [
                .init(icon: "book.fill", title: LE("افهم", "Understand")),
                .init(icon: "square.and.pencil", title: LE("اكتب من ذاكرتك", "Write from memory")),
                .init(icon: "calendar", title: LE("بعد أيام", "Days later")),
                .init(icon: "checkmark.seal.fill", title: LE("أتقنت", "Mastered"))
            ],
            points: [
                LE("تجدها أول تبويب «التدريب»: القواعد، والكتابة، والجمل، والمقالات، والمواقف الواقعية، ومهمات التكلم، والأصوات داخل الجمل.",
                   "You find them at the top of Practice: grammar, writing, sentences, articles, real-life listening, speaking missions and sounds in sentences."),
                LE("تكتب الجملة بنفسك دون خيارات. لا يهم إن كتبت I am أو I'm. لك محاولتان، ثم ترى الجواب وسببه، وتعود الجملة في آخر الدرس.",
                   "You write each sentence yourself, with nothing to choose from. I am and I'm are both fine. You get two tries, then the answer and the reason, and the sentence comes back at the end of the lesson."),
                LE("النجاح مرة لا يعني الإتقان. بعد ثلاثة أيام على الأقل يأتيك «اختبار التثبيت» بجمل أخرى على القاعدة نفسها، وعندها فقط تُحسب متقنة. وكذلك اختبار كل وحدة.",
                   "Passing once is not mastery. At least three days later comes a second check with other sentences on the same rule; only then does it count as mastered. Unit tests work the same way."),
                LE("درس الكتابة: خطة، ونموذج جيد وآخر ضعيف، ثم مسودتك وقائمة تتحقق وأنت تكتب. تصحيح المدرّب اختياري، والمسودة تبقى في جهازك.",
                   "A writing lesson has a plan, a good and a weak model, then your draft with a checklist that updates as you type. The coach's correction is optional, and the draft stays on your device."),
                LE("مهمة التكلم: الموقف نفسه ثلاث مرات بوقت أقصر كل مرة. تُرسل المحاولة الأولى والثالثة للتقييم، والثانية لك وحدك.",
                   "A speaking mission repeats one situation three times with less time each time. The first and third tries are sent for feedback; the second is just for you."),
                LE("في «مواقف واقعية للاستماع» يبدأ المقطع دون نص. اسمعه مرتين وأجب، ثم افتح النص.",
                   "Real-life listening starts without the text. Listen twice, answer, then open the text.")
            ]
        ),
        .init(
            title: LE("المراجعة والأخطاء", "Review and mistakes"),
            icon: "arrow.triangle.2.circlepath",
            tint: AppTheme.success,
            steps: [
                .init(icon: "rectangle.stack.fill", title: LE("مستحق", "Due")),
                .init(icon: "brain.head.profile", title: LE("استرجع", "Recall")),
                .init(icon: "calendar", title: LE("موعد جديد", "Reschedule"))
            ],
            points: [
                LE("شاشة «المراجعة» تجمع مراجعة الدروس المجتازة وبطاقات الكلمات في مكان واحد، وتصل إليها من «اليوم» أو «أنا».",
                   "The Review screen brings completed-lesson reviews and word cards together; open it from Today or Me."),
                LE("«تدرّب على أخطائك» يعيد عليك السؤال الأصلي الذي أخطأت فيه. إذا أجبت صحيحًا يُعلَّم الخطأ كمحسوم. وأخطاء الجمل التي كتبتها تعود أيضًا، وتُقبل كل صيغة صحيحة لها.",
                   "Practise your mistakes replays the original item you missed. A right answer marks the mistake resolved. Sentences you wrote wrongly come back too, and any right wording is accepted."),
                LE("«دفتر الأخطاء» يعرض كل الملاحظات من الدروس والكتابة والنطق والمحادثة مع البحث.",
                   "The mistake notebook lists every note from lessons, writing, pronunciation and conversation, with search.")
            ]
        ),
        .init(
            title: LE("تحدّث واستمع", "Speak and listen"),
            icon: "waveform.and.mic",
            tint: AppTheme.brandSecondary,
            steps: [
                .init(icon: "speaker.wave.2.fill", title: LE("استمع", "Listen")),
                .init(icon: "mic.fill", title: LE("قلّد", "Repeat")),
                .init(icon: "text.word.spacing", title: LE("كلماتك", "Your words"))
            ],
            points: [
                LE("«مدرّب النطق» يختار جملًا من دروسك: استمع بسرعة عادية أو ببطء، ثم قلها مباشرة. انقر أي كلمة في النتيجة لتسمعها وحدها.",
                   "The pronunciation coach picks sentences from your lessons: listen at normal speed or slowly, then say it straight after. Tap any word in the result to hear it alone."),
                LE("في «تدريب المحادثة بالصوت» فعّل «محادثة بدون لمس»: يستمع التطبيق بعد أن ينتهي الطرف الآخر، ويتوقف عندما تصمت، ثم يرد ويتابع.",
                   "In voice conversation, turn on Hands-free: the app listens after your partner speaks, stops when you go quiet, then replies and continues."),
                LE("من «الإعدادات ثم الأصوات الطبيعية» اختر صوتًا أوضح. نزّل الأصوات «المحسّنة» مجانًا من إعدادات iOS: تسهيلات الاستخدام ثم المحتوى المنطوق ثم الأصوات.",
                   "In Settings › Natural voices, choose a clearer voice. Download Enhanced voices for free in iOS Settings › Accessibility › Spoken Content › Voices."),
                LE("درجة «مدرّب النطق» تقريبية وتعتمد على النص الذي تعرّف إليه جهازك. للتقييم صوتًا صوتًا استخدم «أصوات يصعب نطقها».",
                   "The pronunciation coach's score is approximate and based on what your device recognised. For sound-by-sound assessment use Hard sounds.")
            ]
        ),
        .init(
            title: LE("اكتب واقرأ", "Write and read"),
            icon: "pencil.and.scribble",
            tint: AppTheme.brand,
            steps: [
                .init(icon: "list.bullet", title: LE("نوع الكتابة", "Writing type")),
                .init(icon: "pencil", title: LE("اكتب", "Write")),
                .init(icon: "chart.bar.fill", title: LE("التقييم", "Rubric")),
                .init(icon: "arrow.triangle.2.circlepath", title: LE("حسّن", "Improve"))
            ],
            points: [
                LE("في «تدريب الكتابة» اختر نوعًا مثل رسالة أو رأي أو IELTS مهمة 2، فيظهر لك موضوع مقترح. تحصل على درجة وأربعة معايير: إنجاز المهمة والترابط والمفردات والقواعد.",
                   "In the writing coach, choose a type such as email, opinion or IELTS Task 2 to get a suggested task. You get a score and four criteria: task achievement, coherence, vocabulary and grammar."),
                LE("اضغط «اكتب نسخة محسّنة» لتعدّل نصك بنفسك؛ يقارن المدرّب النسختين ويخبرك بما تحسّن.",
                   "Tap Write an improved version to revise it yourself; the coach compares both drafts and tells you what improved."),
                LE("«اشرح أي نص»: صوّر لافتة أو صفحة، أو اختر صورة، أو الصق نصًا. تُقرأ الصورة على جهازك، ثم تحصل على ترجمة وملخص ونسخة أبسط وكلمات وقواعد.",
                   "Explain any text: photograph a sign or page, pick a photo, or paste text. The photo is read on your device, then you get a translation, summary, simpler version, words and grammar.")
            ]
        ),
        .init(
            title: LE("الاختبارات وتقدّمك", "Tests and progress"),
            icon: "stopwatch.fill",
            tint: AppTheme.streak,
            steps: [
                .init(icon: "chart.bar.doc.horizontal", title: LE("تحديد المستوى", "Placement")),
                .init(icon: "timer", title: LE("محاكاة", "Mock test")),
                .init(icon: "number", title: LE("Band تقريبي", "Approx. band")),
                .init(icon: "hexagon.fill", title: LE("مهاراتي", "My skills"))
            ],
            points: [
                LE("«اختبار تحديد المستوى» في «التدريب» يتكيّف مع إجاباتك ويحدد مستواك ومستوى كل مهارة في 10 إلى 15 دقيقة. اختر «لا أعرف» بدل التخمين لنتيجة أدق، ويمكنك إضافة قسمي التحدّث والكتابة. بعده تختار أن تبدأ من مستواك، فتُعلَّم المستويات الأقل في المسار على أنك تجاوزتها، ويكتب لك المدرّب تقريرًا وخطة لأسبوعين.",
                   "The placement test in Practice adapts to your answers and finds your level and each skill's level in 10 to 15 minutes. Choose “I don't know” instead of guessing for a more accurate result, and add the speaking and writing parts if you like. Afterwards you can start at your level, the lower levels are marked as passed in your path, and your coach writes a report and a two-week plan."),
                LE("كل ثمانية أسابيع يذكّرك التطبيق بإعادة الاختبار، ثم يقارن النتيجة بالسابقة: مستواك، وكل مهارة، وكم درست بينهما.",
                   "Every eight weeks the app reminds you to retake it, then compares the result with the last one: your level, each skill, and how much you studied in between."),
                LE("«اختبار تجريبي كامل» يقدّم اختبارين كاملين لكل من IELTS Listening وReading بالشكل الحقيقي: أربعة أجزاء أو ثلاثة نصوص وأربعون سؤالًا ووقت حقيقي، بلا تصحيح حتى التسليم، مع خيار وقت إضافي 25٪. أسئلته لا تظهر في التدريب، وأول محاولة لكل اختبار هي التي تُحتسب.",
                   "The full mock test offers two complete IELTS Listening and Reading tests in the real format: four parts or three passages, 40 questions and real timing, no marking until you submit, and an optional 25% extra time. Its questions never appear in practice, and only your first attempt at each test counts."),
                LE("في Listening يتكلم كل متحدث بصوت طبيعي خاص بلهجة بريطانية أو أمريكية، وتكتب إجابات الإكمال بنفسك مع الالتزام بحد الكلمات كما في الاختبار.",
                   "In Listening each speaker has their own natural British or American voice, and you type completion answers within the word limit, as in the test."),
                LE("في Writing وSpeaking يقيّم المصحح إجابتك على المعايير الأربعة ويعطيك Band لكل معيار وتصحيحات وإجابة بمستوى أعلى. اختبار Speaking كامل بأجزائه الثلاثة: أسئلة قصيرة، ثم بطاقة بدقيقة تحضير ودقيقتين حديث، ثم نقاش.",
                   "In Writing and Speaking the examiner marks your answer on the four criteria, with a band for each, corrections and a higher-band version. The Speaking test has all three parts: short questions, a cue card with one minute to prepare and two minutes to talk, then a discussion."),
                LE("في «أنا ثم مهاراتي ومستواي» ترى ست مهارات ومستواك التقريبي في CEFR واقتراحًا لما تركّز عليه، وكم أنهيت من كل دورة في مستواك. القواعد والجمل لا تُحسب متقنة إلا بعد اختبار التثبيت. هذه تقديرات تعليمية وليست شهادات.",
                   "In Me › My skills and level you see six skills, your estimated CEFR level, a suggested focus, and how much of each course at your level you have done. Rules and sentences count as mastered only after their second check. These are learning estimates, not certificates."),
                LE("في «أنا ثم الإنجازات» أوسمة للدورات لا تُنال بالنقاط، مثل إتقان القواعد الستين. والتقرير الأسبوعي يذكر كم شيئًا ثبت بعد أيام من تعلّمه.",
                   "In Me › Achievements there are course badges that points can't buy, such as mastering all sixty rules. The weekly report says how many things stayed, days after you learned them."),
                LE("«الدوري الأسبوعي» في «أنا» يضعك مع حتى 30 متعلّمًا في دوريك. تُحسب نقاط الأسبوع من الأحد إلى السبت بتوقيت الرياض؛ أول خمسة يصعدون، وفي المجموعات الكبيرة ينزل آخر خمسة.",
                   "The weekly league in Me places you with up to 30 learners in your tier. Points count from Sunday to Saturday, Riyadh time; the top five move up, and in bigger groups the bottom five move down.")
            ]
        ),
        .init(
            title: LE("المساعد الذكي ورصيده", "The AI assistant and its allowance"),
            icon: "sparkles",
            tint: AppTheme.accentTeal,
            steps: [
                .init(icon: "person.crop.circle", title: LE("سجّل الدخول", "Sign in")),
                .init(icon: "gauge.with.dots.needle.50percent", title: LE("رصيد يومي", "Daily allowance")),
                .init(icon: "moon.stars.fill", title: LE("يتجدد ليلًا", "Renews nightly"))
            ],
            points: [
                LE("ميزات الذكاء الاصطناعي (المدرّس المباشر، المدرّب، الكتابة، الشرح، القصص، حلقة اليوم، تقييم النطق من صوتك، تحويل النصوص إلى دروس) تحتاج تسجيل الدخول والإنترنت.",
                   "AI features (live tutor, coach, writing, explanations, stories, daily episode, voice assessment, turning texts into lessons) need sign-in and an internet connection."),
                LE("لكل متعلّم رصيد يومي يظهر أعلى تبويب «التدريب»، ويتجدد عند منتصف الليل بتوقيت الرياض. الإجابات المحفوظة مسبقًا والطلبات الفاشلة لا تُحسب.",
                   "Each learner has a daily allowance shown at the top of Practice; it renews at midnight Riyadh time. Cached answers and failed requests don't count."),
                LE("الدروس والمراجعة ومدرّب النطق والاختبار التجريبي والمسارات تعمل دون إنترنت ولا تستهلك الرصيد. المكتبة تحتاج الإنترنت أول مرة لتنزيل الصوت، ولا تستهلك الرصيد.",
                   "Lessons, review, the pronunciation coach, the mock test and the tracks work offline and don't use the allowance. The library needs the internet once to fetch a voice, and doesn't use the allowance."),
                LE("للمكالمة المباشرة رصيد يومي من الدقائق، وتنتهي المكالمة الواحدة بعد مدة محددة.",
                   "Live calls have a daily allowance of minutes, and each call ends after a set time.")
            ]
        ),
        .init(
            title: LE("المدرّس المباشر", "Live tutor"),
            icon: "phone.fill",
            tint: AppTheme.brand,
            steps: [
                .init(icon: "phone.arrow.up.right.fill", title: LE("اتصل", "Call")),
                .init(icon: "waveform", title: LE("تحدّث", "Talk")),
                .init(icon: "doc.text.fill", title: LE("الملخّص", "Summary"))
            ],
            points: [
                LE("من تبويب «المدرّس» اختر «اتصل بمدرّسك الآن». يسمعك ويرد بصوت طبيعي، ويعرف مستواك ودروسك والكلمات التي تتعثر فيها.",
                   "In the Tutor tab choose Call your tutor now. The tutor hears you, answers in a natural voice and knows your level, lessons and the words you struggle with."),
                LE("اختر المدرّس الذي يناسبك: لكل واحد شخصيته ولهجته: أمريكية أو بريطانية أو أسترالية.",
                   "Choose the teacher who suits you: each has a character and an accent: American, British or Australian."),
                LE("اختر نوع المكالمة: حصة كاملة لها هدف وشرح وتدريب، أو حديث حر، أو تمثيل موقف مثل حجز فندق، أو نقاش يخالفك فيه المدرّس لتدافع عن رأيك.",
                   "Choose the kind of call: a full class with a goal, explanation and practice, a free chat, a role-play such as booking a hotel, or a debate where the tutor disagrees so you defend your view."),
                LE("اختر متى يصحح لك: فورًا، أو في آخر المكالمة حتى لا يقاطعك.",
                   "Choose when you are corrected: at once, or at the end so you aren't interrupted."),
                LE("زر «كتم» يوقف الميكروفون مؤقتًا، والنقر المزدوج بإصبعين يكتم أو يلغي الكتم. يمكنك أيضًا كتابة رسالة أثناء المكالمة.",
                   "Mute pauses the microphone, and a two-finger double-tap mutes or unmutes. You can also type a message during the call."),
                LE("بعد المكالمة تقرير بما أحسنت فيه وما أخطأت، ومنه تمارين جاهزة وكلمات تضيفها إلى مراجعتك. يتذكّر المدرّس مكالماتك إن سمحت بذلك من «الإعدادات ثم الخصوصية».",
                   "After the call you get a report of what went well and what didn't, with exercises made from it and words to add to your review. The tutor remembers past calls if you allow it in Settings › Privacy.")
            ]
        ),
        .init(
            title: LE("المدرّب الفوري", "Instant coach"),
            icon: "chart.line.uptrend.xyaxis",
            tint: AppTheme.accentTeal,
            steps: [
                .init(icon: "lightbulb.fill", title: LE("نصيحة بعد الدرس", "Tip after a lesson")),
                .init(icon: "chart.bar.doc.horizontal.fill", title: LE("تحليل تقدّمك", "Progress analysis"))
            ],
            points: [
                LE("بعد كل درس يكتب لك المدرّب نصيحة قصيرة مبنية على إجاباتك في هذا الدرس، ليست جملًا جاهزة.",
                   "After each lesson the coach writes a short tip based on your answers in that lesson, not canned text."),
                LE("«تحليل مدرّبك وخطة أسبوعك» في تبويب «المدرّس» يقرأ تقدّمك كله ويخبرك بنقاط قوتك وضعفك وما تفعله هذا الأسبوع.",
                   "Your coach's analysis and weekly plan in the Tutor tab reads all your progress and tells you your strengths, weaknesses and what to do this week.")
            ]
        ),
        .init(
            title: LE("قصص وحلقات وألعاب", "Stories, episodes and games"),
            icon: "gamecontroller.fill",
            tint: AppTheme.warning,
            steps: [
                .init(icon: "book.fill", title: LE("قصة تفاعلية", "Interactive story")),
                .init(icon: "tv.fill", title: LE("حلقتك اليومية", "Daily episode")),
                .init(icon: "gamecontroller.fill", title: LE("ألعاب صوتية", "Audio games"))
            ],
            points: [
                LE("«القصة التفاعلية» تكتب لك قصة من مستواك، وتختار أنت ما يحدث بعد كل مشهد.",
                   "Interactive story writes a story at your level, and you choose what happens after each scene."),
                LE("«حلقتك اليومية» حلقة صوتية قصيرة جديدة كل يوم مع أسئلة فهم.",
                   "Your daily episode is a new short audio episode every day with comprehension questions."),
                LE("الألعاب الصوتية تختبر الاستماع والمفردات بجولات سريعة من كلمات مستواك. إذا تكررت نفس الأنشطة يقترح عليك التطبيق شيئًا مختلفًا.",
                   "Audio games test listening and vocabulary in quick rounds from your level's words. If you keep repeating the same activities, the app suggests something different."),
                LE("يمكنك جعل التعليمات بالعربية دائمًا من «الإعدادات».",
                   "You can switch instructions to Arabic in Settings.")
            ]
        ),
        .init(
            title: LE("مكتبة الاستماع", "Listening library"),
            icon: "books.vertical.fill",
            tint: AppTheme.accentTeal,
            steps: [
                .init(icon: "headphones", title: LE("استمع", "Listen")),
                .init(icon: "hand.tap.fill", title: LE("احفظ كلمة", "Save a word")),
                .init(icon: "questionmark.circle", title: LE("أسئلة", "Questions"))
            ],
            points: [
                LE("تجدها في «اليوم» وفي «التدريب»: بودكاست لكل مستوى، وكتب مسموعة، ومسلسل صوتي من مواسم، وأخبار اليوم مكتوبة بمستواك.",
                   "Find it in Today and in Practice: podcasts for every level, audiobooks, an audio drama in seasons, and today's news written at your level."),
                LE("أثناء الاستماع انقر أي جملة لترى كلماتها، وانقر أي كلمة لتعرف معناها وتضيفها إلى مراجعتك.",
                   "While listening, tap a sentence to see its words, and tap any word to get its meaning and add it to your review."),
                LE("يمكنك إضافة ضجيج غرفة أو شارع أو ناس يتكلمون، لتتعوّد على فهم الإنجليزية كما تُسمع في الواقع.",
                   "You can add the noise of a room, a street or people talking, to get used to English as it is heard in real life."),
                LE("«حوّل أي نص إلى درس»: ألصق مقالًا أو اختر ملف نص أو PDF، فيصير درسًا مسموعًا بمستواك مع كلمات وأسئلة.",
                   "Turn any text into a lesson: paste an article or choose a text or PDF file, and it becomes a spoken lesson at your level with words and questions."),
                LE("«الإعدادات ثم تحديث المحتوى» يجلب الدروس والنصوص الجديدة والمصحّحة دون نسخة جديدة من التطبيق، ولا يمسّ تقدّمك.",
                   "Settings › Content update brings new and corrected lessons and texts without a new version of the app, and leaves your progress as it is.")
            ]
        ),
        .init(
            title: LE("تعلّم والهاتف مقفل", "Learn with the phone locked"),
            icon: "lock.fill",
            tint: AppTheme.brand,
            steps: [
                .init(icon: "headphones", title: LE("شغّل", "Play")),
                .init(icon: "lock.fill", title: LE("اقفل", "Lock")),
                .init(icon: "mic.fill", title: LE("أجب", "Answer"))
            ],
            points: [
                LE("«دروس صوتية» في «التدريب»: تسمع المعنى، ثم لك لحظة لتتذكر الكلمة قبل أن تسمعها. تستمر والهاتف مقفل.",
                   "Audio lessons, in Practice: you hear the meaning and get a moment to recall the word before it is said. They continue with the phone locked."),
                LE("زر السماعة: ضغطة توقف أو تكمل، وضغطتان للجملة التالية، وثلاث لإعادة الجملة. إعادتها مرة ثانية تقرؤها ببطء.",
                   "Earphone button: one press pauses or resumes, two go to the next sentence, three repeat it. Repeating again reads it slowly."),
                LE("«بلا لمس»: تسمع الكلمة ثم نغمة قصيرة، فتقولها، فيخبرك إن أصبت. لا تحتاج إلى الشاشة إطلاقًا. إن لم يسمعك والهاتف مقفل فاترك قفله مفتوحًا.",
                   "Hands-free: you hear a word and a short tone, say it, and are told whether you got it. You never need the screen. If it doesn't hear you with the phone locked, leave it unlocked."),
                LE("«وضع السيارة»: ثلاثة أزرار كبيرة فقط. ابدأ الدرس قبل أن تتحرك.",
                   "Car mode: just three large buttons. Start the lesson before you drive."),
                LE("تجد أيضًا مجموعات من المفردات الأكثر استخدامًا في مستواك، عشر كلمات في كل درس صوتي.",
                   "You also find sets of the most-used words at your level, ten to an audio lesson."),
                LE("«مستوى كامل دون إنترنت» في «أنا»: ينزّل أصوات الدروس والحلقات لمستوى كامل.",
                   "A full level offline, in Me: downloads the voices of a whole level's lessons and episodes.")
            ]
        ),
        .init(
            title: LE("النطق والطلاقة", "Pronunciation and fluency"),
            icon: "mouth.fill",
            tint: AppTheme.streak,
            steps: [
                .init(icon: "ear", title: LE("ميّز", "Tell apart")),
                .init(icon: "mic.fill", title: LE("سجّل", "Record")),
                .init(icon: "list.bullet", title: LE("صوتًا صوتًا", "Sound by sound"))
            ],
            points: [
                LE("«أصوات يصعب نطقها»: شرح لوضع اللسان والشفتين تحسه بيدك ونفَسك، ثم كلمتان متشابهتان تميّز بينهما، ثم تسجيل.",
                   "Hard sounds: how to place your tongue and lips, felt with your hand and breath, then two similar words to tell apart, then a recording."),
                LE("تقييم التسجيل يستمع إلى صوتك نفسه، لا إلى النص، ويخبرك أي صوت في أي كلمة يحتاج إلى تعديل وكيف. وهو تقدير تعليمي.",
                   "The assessment listens to your voice itself, not to a transcript, and says which sound in which word to change and how. It is an educational estimate."),
                LE("«النبر والنغمة والكلام السريع»: لماذا تُسمع gonna بدل going to، وأي كلمة تُقال أقوى.",
                   "Stress, tune and fast speech: why going to sounds like gonna, and which word is said more strongly."),
                LE("«دقيقة بلا توقف» تقيس سرعتك وصمتك من التسجيل، و«صوتي كل شهر» يحفظ على جهازك تسجيلًا للنص نفسه لتسمع الفرق.",
                   "One minute non-stop measures your speed and pauses from the recording, and My voice each month keeps a recording of the same text on your device so you hear the difference.")
            ]
        ),
        .init(
            title: LE("مسارات إضافية", "More tracks"),
            icon: "signpost.right.and.left.fill",
            tint: AppTheme.brandSecondary,
            steps: [
                .init(icon: "textformat.abc", title: LE("الأساس", "Basics")),
                .init(icon: "quote.bubble", title: LE("تعابير", "Expressions")),
                .init(icon: "doc.text.magnifyingglass", title: LE("STEP", "STEP"))
            ],
            points: [
                LE("في «التدريب ثم مسارات إضافية»: القراءة من الصفر، وآلاف الكلمات الشائعة داخل عبارات جاهزة، والأفعال المركبة والتعابير، والقواعد بالمقارنة مع العربية.",
                   "In Practice › More tracks: reading from zero, thousands of common words inside ready phrases, phrasal verbs and idioms, and grammar compared with Arabic."),
                LE("مسارات مهنية: الأعمال والصحة والتقنية والسفر، ومواقف متقدمة مثل التفاوض والعروض. كل درس فيه حوار وعبارات وتمثيل موقف مع المدرّس.",
                   "Career tracks: business, health care, technology, travel, and advanced situations such as negotiating and presenting. Each lesson has a dialogue, phrases and a role-play with the tutor."),
                LE("نماذج STEP كاملة للتدريب كتبناها نحن على شكل الاختبار، وليست أسئلة من اختبارات سابقة.",
                   "Full STEP practice forms, written by us in the test's format; they are not questions from past tests."),
                LE("«الإنجليزية ببرايل» يشرح الاختصارات في برايل الإنجليزي الموحد نقطة نقطة.",
                   "English in braille explains Unified English Braille contractions dot by dot."),
                LE("في «المسار»: بعد كل وحدة اختبار إتقان بأسئلة جديدة تعيده بعد مدة لتتأكد أنك لم تنسَ، وفي نهاية المستوى مشروع: مكالمة وقصة وكتابة.",
                   "In Path: each unit ends with a mastery test with new questions, retaken later to be sure you still know it; each level ends with a project: a call, a story and writing.")
            ]
        ),
        .init(
            title: LE("سيري والأداة والساعة", "Siri, widget and watch"),
            icon: "square.grid.2x2.fill",
            tint: AppTheme.success,
            steps: [
                .init(icon: "mic.circle", title: LE("سيري", "Siri")),
                .init(icon: "square.grid.2x2.fill", title: LE("الأداة", "Widget")),
                .init(icon: "applewatch", title: LE("الساعة", "Watch"))
            ],
            points: [
                LE("قل لسيري: «ابدأ مراجعتي في EnglishNova»، أو «اتصل بمدرّسي»، أو «شغّل درسًا صوتيًا»، أو «خطة اليوم»، أو «كلمة اليوم».",
                   "Tell Siri “Start my review in EnglishNova”, “Call my teacher”, “Play an audio lesson”, “Today's plan” or “Word of the day”."),
                LE("أداة «كلمة اليوم» للشاشة الرئيسية وشاشة القفل تعرض كلمة جديدة كل يوم وعدد مراجعاتك المستحقة.",
                   "The Word of the day widget, for the Home and Lock Screen, shows a new word each day and how many reviews are due."),
                LE("تطبيق الساعة مستقل ويُثبَّت وحده: كلمة اليوم، وجولة سريعة من عشر كلمات.",
                   "The watch app is separate and installed on its own: the word of the day and a quick round of ten words.")
            ]
        ),
        .init(
            title: LE("مع الأصدقاء، وأين أنت بصدق", "With friends, and where you really are"),
            icon: "person.3.fill",
            tint: AppTheme.gold,
            steps: [
                .init(icon: "person.3.fill", title: LE("مجموعة", "Group")),
                .init(icon: "scope", title: LE("الصدق", "Honest board")),
                .init(icon: "rosette", title: LE("شهادة", "Certificate"))
            ],
            points: [
                LE("«مجموعات الأصدقاء» في «أنا»: أنشئ مجموعة وأرسل رمزها، ولكم هدف أسبوعي مشترك تجمعون نقاطه معًا.",
                   "Friend groups, in Me: create a group and share its code; you have one weekly goal you reach together."),
                LE("«أين أنا بصدق؟» يعرض الكلمات التي أتقنتها حقًا، والتي توشك أن تنساها، وموعد إنهاء مستواك بسرعتك الحالية. إن لم تكفِ البيانات يقول ذلك.",
                   "Where am I, honestly? shows the words you have truly mastered, those you are about to forget, and when you will finish your level at your current pace. If there isn't enough data, it says so."),
                LE("«شهاداتي»: شهادة إتمام لكل مستوى تنهي معظم دروسه، برمز يتحقق منه أي شخص. ليست شهادة رسمية معتمدة.",
                   "My certificates: a completion certificate for each level once you finish nearly all its lessons, with a code anyone can check. It is not an official qualification.")
            ]
        ),
        .init(
            title: LE("VoiceOver واختصارات الوصول", "VoiceOver and access shortcuts"),
            icon: "accessibility",
            tint: AppTheme.success,
            steps: [
                .init(icon: "hand.tap.fill", title: LE("نقر مزدوج بإصبعين", "Two-finger double-tap")),
                .init(icon: "arrow.uturn.backward", title: LE("إيماءة الرجوع", "Escape gesture")),
                .init(icon: "list.bullet.indent", title: LE("العناوين", "Headings"))
            ],
            points: [
                LE("النقر المزدوج بإصبعين (Magic Tap) يعيد صوت السؤال في الدروس، ويبدأ التسجيل أو يوقفه في مدرّب النطق.",
                   "A two-finger double-tap (Magic Tap) replays the question audio in lessons and starts or stops recording in the pronunciation coach."),
                LE("إيماءة الرجوع (حرف Z بإصبعين) تسأل قبل الخروج من الدرس أو الاختبار حتى لا تضيع إجاباتك.",
                   "The escape gesture (two-finger Z) asks before leaving a lesson or test so your answers aren't lost."),
                LE("يقرأ VoiceOver نتيجة كل إجابة تلقائيًا، ويعلن الوقت المتبقي في الاختبار عند 10 و5 ودقيقة واحدة.",
                   "VoiceOver reads each answer's result automatically and announces time left in a test at 10, 5 and 1 minutes."),
                LE("الدوّار: إضافة إلى العناوين، تجد فيه الأسئلة في الاختبارات القصيرة، وما يحتاج إلى تصحيح في تقييم النطق.",
                   "Rotor: besides headings, it has the questions in quizzes and the points to correct in a pronunciation assessment."),
                LE("النص الإنجليزي داخل العربي يُقرأ بصوت إنجليزي، ويصل إلى سطر برايل بلغته الصحيحة.",
                   "English inside Arabic is read with an English voice and reaches a braille display in its own language."),
                LE("لكل حدث نغمة واهتزاز مختلفان: الإجابة الصحيحة، والخاطئة، وبدء التسجيل وانتهاؤه، وإنهاء الدرس.",
                   "Each event has its own sound and vibration: right, wrong, recording started and stopped, lesson finished.")
            ]
        ),
        .init(
            title: LE("الحساب والخصوصية", "Account and privacy"),
            icon: "lock.shield.fill",
            tint: AppTheme.warning,
            steps: [
                .init(icon: "g.circle.fill", title: "Google"),
                .init(icon: "checkmark.shield.fill", title: LE("تحقق الخادم", "Server verification")),
                .init(icon: "icloud.fill", title: LE("مزامنة", "Sync"))
            ],
            points: [
                LE("يمكنك التعلّم دون حساب. الحساب (بريد أو Google) يحفظ تقدّمك ويتيح المساعد الذكي.",
                   "You can learn without an account. An account (email or Google) keeps your progress and enables the AI assistant."),
                LE("عند تسجيل الدخول بـ Google يتحقق خادم EnglishNova من الرمز قبل إنشاء الجلسة، ويُربط بحسابك الموجود إن كان البريد نفسه.",
                   "With Google sign-in, the EnglishNova server verifies the token before creating a session and links it to your existing account if the email matches."),
                LE("التذكيرات تُخطط على جهازك بحسب تقدّمك، وتتوقف تلقائيًا بعد أسبوعين بلا دراسة. راجع سياسة الخصوصية لمعرفة ما يُرسل وما يبقى على جهازك.",
                   "Reminders are planned on your device from your progress and stop automatically after two quiet weeks. See the Privacy Policy for what is sent and what stays on your device."),
                LE("«الإعدادات ثم الخصوصية» تتحكم فيها بذاكرة المدرّس والتخصيص وملخّصات المكالمات، وتحذف ما حُفظ عنك.",
                   "Settings › Privacy lets you control tutor memory, personalisation and call summaries, and delete what was kept."),
                LE("إذا واجهت مشكلة: «الإعدادات ثم التشخيص والدعم» ثم «أرسل تقرير التشخيص»، وأرسل رمز التقرير للدعم على X ‎@x_Abdulla0.",
                   "If something goes wrong: Settings › Diagnostics and support › Send the diagnostics report, then send the report code to support on X @x_Abdulla0.")
            ]
        )
    ] }
}
