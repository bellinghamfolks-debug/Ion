import SwiftUI

struct UsageGuideView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(LE(
                    "كيف تستخدم EnglishNova، قسمًا قسمًا. الصور لقطات من شاشات التطبيق بحساب تجريبي، ولكل صورة وصف يقرؤه VoiceOver.",
                    "How to use EnglishNova, part by part. The pictures are of the app's own screens with an example learner, and each has a description for VoiceOver."
                ))
                .font(.subheadline)
                .foregroundStyle(.secondary)

                ForEach(Self.sections) { section in
                    InfoCard(title: section.title, systemImage: section.icon, tint: section.tint) {
                        if !section.pictures.isEmpty { GuidePictureRow(pictures: section.pictures) }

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
        /// Pictures of the screens themselves.
        let pictures: [GuidePicture]
        let points: [String]
    }

    private static var sections: [GuideSection] { [
        .init(
            title: LE("ابدأ في دقيقة", "Get started in a minute"),
            icon: "sparkles",
            tint: AppTheme.brand,
            pictures: [.start],
            points: [
                LE("أربعة أسئلة: هدفك، ومستواك، وكم دقيقة في اليوم، وكم يومًا في الأسبوع. ثم ترى يومك ويبدأ أول درس.",
                   "Four questions: your goal, your level, how many minutes a day and how many days a week. Then you see your day and the first lesson starts."),
                LE("لا تعرف مستواك؟ اختر «لا أعرف مستواي»، ويبدأ اختبار يحدده لك.",
                   "Not sure of your level? Choose “I don't know my level” and a test finds it for you."),
                LE("في التطبيق أربعة تبويبات: «اليوم» يقودك، و«الدروس» فيه المنهج كله، و«تدرّب» تختار منه بنفسك، و«أنا» فيه مراجعتك وتقدّمك وإعداداتك.",
                   "There are four tabs: Today leads you, Lessons has the whole course, Practice is where you choose for yourself, and Me has your review, progress and settings."),
                LE("في أسبوعك الأول يفتح لك «تدرّب» بابًا جديدًا كل يوم. وزر «أظهر كل شيء» يعرض الأبواب كلها متى أردت.",
                   "In your first week Practice opens a new door every day. Show everything brings out all of them whenever you like.")
            ]
        ),
        .init(
            title: LE("يومك", "Your day"),
            icon: "sun.max.fill",
            tint: AppTheme.warning,
            pictures: [.today, .step],
            points: [
                LE("زر «ابدأ يومي» يفتح الخطوة الأولى. حين تنتهي يظهر زر «التالي» أسفل الشاشة ويفتح ما بعدها، دون الرجوع إلى أي قائمة.",
                   "Start my day opens the first step. When it is done, a Next button at the bottom of the screen opens the one after it, with no menus in between."),
                LE("أعلى كل خطوة سبب اختيارها: كلمات حان وقتها، أو أضعف مهاراتك، أو خطأ تكرر معك، أو لأن مدرّبك طلبها.",
                   "At the top of each step is why it was chosen: words that are due, your weakest skill, a mistake that keeps coming back, or a wish of your coach."),
                LE("اخرج متى شئت: مكانك محفوظ، حتى داخل الدرس، وتكمل من السؤال نفسه.",
                   "Leave whenever you like: your place is saved, even inside a lesson, and you go on from the same question."),
                LE("«غيّر هذه الخطوة» يعطيك غيرها للمهارة نفسها. و«يوم صعب؟» يختصر يومك إلى عشر دقائق. و«عندي وقت أكثر» يضيف خطوة.",
                   "Change this step gives you another for the same skill. A hard day? cuts the day to ten minutes. I have more time adds a step."),
                LE("وقتك يُحسب بما درسته فعلًا، ويتوقف العدّ إذا خرجت من التطبيق. إذا أنهيت خطواتك أسرع من المتوقع قلنا لك كم بقي من وقتك وعرضنا ما يناسبه. وإذا انتهى وقتك قبل الخطوات فاضغط «يكفيني اليوم»، فلست مطالبًا بالباقي.",
                   "Your time is what you really studied, and the clock stops when you leave the app. If you finish your steps sooner than expected, we say how much of your time is left and offer something that fits it. If your time is over before the steps are, press That's enough for today: you don't owe the rest."),
                LE("إذا انتهى يومك وبقي نصف الدرس، أو لم يكن في يومك درس، وجدت في الصفحة الأخيرة زرًا يكمله. هو اختياري، فيومك مكتمل وسلسلتك محفوظة. وإذا درست أكثر من وقتك ثلاثة أيام دراسة متتالية سألناك: هل نزيد وقتك قليلًا؟",
                   "When your day is over and half of the lesson is left, or the day had no lesson, a button on the last page goes on with it. It's up to you: the day is complete and your streak is safe. If you study beyond your time on three study days in a row, we ask whether to add a little."),
                LE("في آخر اليوم سؤال واحد: سهل أم مناسب أم صعب؟ جوابك يغيّر مقدار الجديد في أيامك القادمة، ويمكنك تجاهله.",
                   "At the end there is one question: easy, just right or hard? Your answer changes how much is new in the next days, and you can ignore it."),
                LE("في الأيام الطويلة استراحات، وفي الأيام القصيرة يُقسم الدرس الطويل على يومين، وتتدرب في بعضها على شيء آخر من التطبيق بدل الدرس.",
                   "Long days have rests, and on short days a long lesson is split over two days, and some of them practise something else from the app instead."),
                LE("إذا ضعفت نتيجتان متتاليتان خففنا ما بقي من يومك وحدنا. ومدة كل خطوة تُحسب بسرعتك أنت، وما تكرر تخطيه يرتاح أسبوعًا ثم يعود.",
                   "If two results in a row are weak, we lighten the rest of your day by ourselves. The length of each step follows your own speed, and what you keep skipping rests for a week and then returns."),
                LE("إذا سجّلت الدخول وجدت اليوم نفسه على كل أجهزتك.",
                   "If you are signed in, you find the same day on all your devices.")
            ]
        ),
        .init(
            title: LE("أسبوعك وسلسلتك", "Your week and your streak"),
            icon: "calendar",
            tint: AppTheme.success,
            pictures: [.week],
            points: [
                LE("اختر أيامك من «أنا ثم الإعدادات ثم يومي وأسبوعي». أيام الراحة لا تقطع سلسلتك، ولا يصلك فيها تذكير.",
                   "Choose your days in Me › Settings › My day and week. Days off don't break your streak and bring no reminders."),
                LE("من خمسة أيام فأكثر يكون في الأسبوع يوم مراجعة خفيف لا جديد فيه. يمكنك تغيير موعده أو إيقافه.",
                   "From five days a week, one is a light review day with nothing new. You can move it or turn it off."),
                LE("ما يفوتك لا يتراكم. وإذا غبت أيامًا بدأ يوم عودتك بخفة.",
                   "What you miss doesn't pile up. If you were away for days, your first day back starts gently."),
                LE("بعد غياب أسبوع أو أكثر تكبر أيامك تدريجيًا: نصف، ثم ثلاثة أرباع، ثم يوم كامل تقريبًا.",
                   "After a week or more away, your days grow back gradually: half, then three quarters, then nearly whole."),
                LE("كل 7 أيام دراسة تربح «حماية سلسلة» تحفظها إذا فاتك يوم، وتحتفظ بحمايتين كحد أقصى.",
                   "Every 7 study days you earn a streak freeze that saves your streak if you miss a day; you can hold two.")
            ]
        ),
        .init(
            title: LE("كيف يتابعك التطبيق", "How the app follows you"),
            icon: "scope",
            tint: AppTheme.streak,
            pictures: [.progress, .road],
            points: [
                LE("خطأ يتكرر ثلاث مرات في الدروس أو الكتابة أو المكالمات أو النطق يصبح هدفًا، ويدخل في أيامك حتى تنجح فيه في يومين مختلفين. تجد أهدافك في «أنا ثم تقدّمي».",
                   "A mistake made three times in lessons, writing, calls or pronunciation becomes a goal and joins your days until you get it right on two different ones. Your goals are in Me › My progress."),
                LE("المهارة الأضعف تأخذ وقتًا أكثر، وما تدربت عليه أمس يأخذ أقل. وإذا تراكمت المراجعة قلّت الكلمات الجديدة.",
                   "The weakest skill gets more time, and what you practised yesterday gets less. When reviews pile up, new words become fewer."),
                LE("إذا تكرر خطؤك في قاعدة فحصنا القاعدة التي تقوم عليها بأربع جمل («نتأكد من الأساس»). فإن كانت هي السبب أعدنا تعليمها أولًا.",
                   "If you keep missing a rule, we check the rule it stands on with four sentences (Checking the base). If that is the cause, it is taught again first."),
                LE("حين تنهي دروس مستواك يختبرك وينقلك إلى التالي وحده. لا تحتاج إلى متابعة ذلك.",
                   "When you finish your level's lessons, it tests you and moves you up by itself. There is nothing for you to keep track of."),
                LE("كل هذا يُحسب على جهازك، ويعمل دون إنترنت ودون رصيد. ومع حساب وإنترنت يضيف «مدرّبك» فهم السبب وراء أخطائك.",
                   "All of this is worked out on your device, offline and without using your allowance. With an account and the internet, Your coach adds the reason behind your mistakes.")
            ]
        ),
        .init(
            title: LE("الأبواب الثمانية", "The eight doors"),
            icon: "square.grid.2x2.fill",
            tint: AppTheme.brandSecondary,
            pictures: [.practice],
            points: [
                LE("في «تدرّب»: المدرّس، والاستماع، والقراءة، والنطق، والكتابة، والقواعد والكلمات، والاختبارات، والألعاب. أول كل باب «الأنسب لك الآن».",
                   "In Practice: the tutor, listening, reading, pronunciation, writing, grammar and words, tests, and games. Each door begins with what is best for you now."),
                LE("البحث في كل تبويب يصل إلى كل المحتوى: الدروس والقواعد والمقالات والمواقف والحلقات والكلمات. اكتب بالعربية أو الإنجليزية، والهمزات والتشكيل لا تؤثر.",
                   "Search reaches everything: lessons, rules, articles, conversations, episodes and words. Type in Arabic or English; hamzas and vowel marks don't matter."),
                LE("«كلمة اليوم» في «أنا ثم كلماتي»، وفي أداة الشاشة الرئيسية.",
                   "The word of the day is in Me › My words, and in the Home Screen widget.")
            ]
        ),
        .init(
            title: LE("الدروس", "Lessons"),
            icon: "map.fill",
            tint: AppTheme.accentTeal,
            pictures: [.lessons, .question],
            points: [
                LE("في «الدروس» ترى كل وحدة كطريق: مكتمل، ثم «ابدأ من هنا»، ثم ما لم يبدأ. كل الدروس مفتوحة.",
                   "Lessons shows each unit as a trail: done, then Start here, then not started. Every lesson stays open."),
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
            pictures: [.grammar],
            points: [
                LE("تجدها خلف أبواب «تدرّب»: القواعد، والكتابة، والجمل، والمقالات، والمواقف الواقعية، ومهمات التكلم، والأصوات داخل الجمل.",
                   "You find them behind the doors of Practice: grammar, writing, sentences, articles, real-life listening, speaking missions and sounds in sentences."),
                LE("تكتب الجملة بنفسك دون خيارات. لا يهم إن كتبت I am أو I'm. لك محاولتان، ثم ترى الجواب وسببه، وتعود الجملة في آخر الدرس.",
                   "You write each sentence yourself, with nothing to choose from. I am and I'm are both fine. You get two tries, then the answer and the reason, and the sentence comes back at the end of the lesson."),
                LE("النجاح مرة لا يعني الإتقان. بعد ثلاثة أيام على الأقل يأتيك «اختبار التثبيت» بجمل أخرى على القاعدة نفسها، وعندها فقط تُحسب متقنة. وكذلك اختبار كل وحدة.",
                   "Passing once is not mastery. At least three days later comes a second check with other sentences on the same rule; only then does it count as mastered. Unit tests work the same way."),
                LE("وبعد الإتقان نسألك مرة أخرى بعد أسبوعين، ثم ستة أسابيع، ثم أربعة أشهر. إذا نسيت عادت القاعدة إلى أيامك.",
                   "After you master something, we ask again two weeks later, then six weeks, then four months. If you forgot it, it comes back into your days."),
                LE("مواعيد المراجعة تتعلم من ذاكرتك: إن كنت تنسى أسرع من المتوقع قرّبناها، وإن كنت تتذكر أطول باعدناها. وفي صفحة كل قاعدة ترى احتمال أنك تعرفها، ومدى ثقتنا في هذا الحكم.",
                   "Review dates learn from your memory: if you forget faster than expected they come closer, and if you remember longer they move apart. On the page of each rule you see the chance that you know it and how sure we are."),
                LE("درس الكتابة: خطة، ونموذج جيد وآخر ضعيف، ثم مسودتك وقائمة تتحقق وأنت تكتب. التصحيح اختياري، والمسودة تبقى في جهازك.",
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
            pictures: [.review],
            points: [
                LE("شاشة «المراجعة» تجمع مراجعة الدروس المجتازة وبطاقات الكلمات في مكان واحد، وتصل إليها من «أنا ثم مراجعتي».",
                   "The Review screen brings completed-lesson reviews and word cards together; open it from Me › My review."),
                LE("تُسأل عن كل كلمة بأربع طرق: تقرؤها، وتسمعها، وتكتبها، وتستعملها في جملتها. نختار الطريقة التي لم تثبتها بعد. وما تكتبه يُصحَّح وحده.",
                   "Each word is asked in four ways: reading it, hearing it, writing it, and using it in its sentence. We choose the one you haven't shown yet, and what you type is marked for you."),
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
            pictures: [.speaking],
            points: [
                LE("«قلّد النطق» يختار جملًا من دروسك: استمع بسرعة عادية أو ببطء، ثم قلها مباشرة. انقر أي كلمة في النتيجة لتسمعها وحدها.",
                   "Imitate the pronunciation picks sentences from your lessons: listen at normal speed or slowly, then say it straight after. Tap any word in the result to hear it alone."),
                LE("في «محادثة بالصوت» فعّل «محادثة بدون لمس»: يستمع التطبيق بعد أن ينتهي الطرف الآخر، ويتوقف عندما تصمت، ثم يرد ويتابع.",
                   "In Voice conversation, turn on Hands-free: the app listens after your partner speaks, stops when you go quiet, then replies and continues."),
                LE("من «الإعدادات ثم الصوت» اختر صوتًا أوضح. نزّل الأصوات «المحسّنة» مجانًا من إعدادات iOS: تسهيلات الاستخدام ثم المحتوى المنطوق ثم الأصوات.",
                   "In Settings › Voice, choose a clearer voice. Download Enhanced voices for free in iOS Settings › Accessibility › Spoken Content › Voices."),
                LE("درجة «قلّد النطق» تقريبية وتعتمد على النص الذي تعرّف إليه جهازك. للتقييم صوتًا صوتًا استخدم «أصوات يصعب نطقها».",
                   "The score of Imitate the pronunciation is approximate and based on what your device recognised. For sound-by-sound assessment use Hard sounds.")
            ]
        ),
        .init(
            title: LE("اكتب واقرأ", "Write and read"),
            icon: "pencil.and.scribble",
            tint: AppTheme.brand,
            pictures: [.writing],
            points: [
                LE("في «صحّح ما كتبته» اختر نوعًا مثل رسالة أو رأي أو IELTS مهمة 2، فيظهر لك موضوع مقترح. تحصل على درجة وأربعة معايير: إنجاز المهمة والترابط والمفردات والقواعد.",
                   "In Correct what I wrote, choose a type such as email, opinion or IELTS Task 2 to get a suggested task. You get a score and four criteria: task achievement, coherence, vocabulary and grammar."),
                LE("اضغط «اكتب نسخة محسّنة» لتعدّل نصك بنفسك؛ يقارن المصحّح النسختين ويخبرك بما تحسّن.",
                   "Tap Write an improved version to revise it yourself; the coach compares both drafts and tells you what improved."),
                LE("«رتّب الجملة» في باب الكتابة: ترى المعنى بالعربية وتختار الكلمات بترتيبها. و«تدريب الاستماع» في باب الاستماع: ست جمل من مستواك تسمعها وتكتبها. وما تخطئ فيه يعود إليك.",
                   "Build the sentence, in Writing: you see the meaning in Arabic and choose the words in order. Listening practice, in Listening: six sentences at your level to hear and write. What you miss comes back to you."),
                LE("«اشرح أي نص»: صوّر لافتة أو صفحة، أو اختر صورة، أو الصق نصًا. تُقرأ الصورة على جهازك، ثم تحصل على ترجمة وملخص ونسخة أبسط وكلمات وقواعد.",
                   "Explain any text: photograph a sign or page, pick a photo, or paste text. The photo is read on your device, then you get a translation, summary, simpler version, words and grammar.")
            ]
        ),
        .init(
            title: LE("الاختبارات وتقدّمك", "Tests and progress"),
            icon: "stopwatch.fill",
            tint: AppTheme.streak,
            pictures: [.tests, .skills],
            points: [
                LE("«اختبار تحديد المستوى» في «تدرّب ثم الاختبارات» يتكيّف مع إجاباتك ويحدد مستواك ومستوى كل مهارة في 10 إلى 15 دقيقة. اختر «لا أعرف» بدل التخمين لنتيجة أدق، ويمكنك إضافة قسمي التحدّث والكتابة. أول اختبار لك يحدد بداية المنهج وحده. وإذا أعدته بنفسك لاحقًا اخترت أن تنتقل إلى نتيجته أو تبقى. وتُعلَّم المستويات الأقل في الدروس على أنك تجاوزتها، ويكتب لك مدرّبك تقريرًا.",
                   "The placement test in Practice › Tests adapts to your answers and finds your level and each skill's level in 10 to 15 minutes. Choose “I don't know” instead of guessing for a more accurate result, and add the speaking and writing parts if you like. Your first test decides by itself where the course begins. If you retake it on your own later, you choose whether to move to its result or stay. The lower levels are marked as passed in your path, and your coach writes a report."),
                LE("الطريق تلقائي من أول درس حتى ختام المنهج. إذا كانت نتائجك ممتازة عرضنا عليك اختبار الوحدة قبل دروسها، وفيه كلمات وجمل كاملة تكتبها، ومن 90 بالمئة تتجاوزها. وحين تنهي دروس مستواك يدخل مشروعه في أيامك مهمةً مهمة، ثم اختباره، ثم تنتقل وحدك إلى المستوى التالي. وإن قال الاختبار «ليس بعد» ركزت أيامك على ما نقص، ثم نختبرك مرة أخرى بعد أسبوعين.",
                   "The way is automatic from the first lesson to the end of the course. If your results are excellent, you are offered a unit's test before its lessons, with words and whole sentences to write, and from 90 percent you skip them. When you finish a level's lessons, its project joins your days one task at a time, then its test, and then you move up without asking. If the test says not yet, your days work on what was missing and you are tested again after two weeks."),
                LE("كل ثمانية أسابيع يدخل الاختبار في يومك من جديد، ثم يقارن النتيجة بالسابقة: مستواك، وكل مهارة، وكم درست بينهما.",
                   "Every eight weeks the test joins your day again, then compares the result with the last one: your level, each skill, and how much you studied in between."),
                LE("«مهاراتي ومستواي» تفصل ما تدرسه عما أثبتّه في الاختبار. وإذا سبقت القراءة عندك المحادثة، جاء تدريب كل واحدة من مستواها. واختبار المستوى لا يعيد عليك أسئلة سابقة.",
                   "My skills and level keeps what you study apart from what you have proved in a test. If your reading is ahead of your speaking, each is practised at its own level. The level test doesn't repeat earlier questions."),
                LE("أحيانًا تجد خطوة «على غير موعد»: أسئلة قليلة عن أشياء قديمة دون تنبيه. و«أين أنا بصدق؟» تعرض ما بقي منها بعد 7 و30 و90 يومًا. و«طريقك القادم» يعرض أسبوعك وشهرك والأشهر الثلاثة القادمة بسرعتك.",
                   "Sometimes you find a step called Without warning: a few questions on old things. Where am I, honestly? shows what is still there after 7, 30 and 90 days. The road ahead shows your week, your month and the next three months at your own pace."),
                LE("«اختبار IELTS تجريبي» يقدّم اختبارين كاملين لكل من IELTS Listening وReading بالشكل الحقيقي: أربعة أجزاء أو ثلاثة نصوص وأربعون سؤالًا ووقت حقيقي، بلا تصحيح حتى التسليم، مع خيار وقت إضافي 25٪. أسئلته لا تظهر في التدريب، وأول محاولة لكل اختبار هي التي تُحتسب.",
                   "The IELTS mock test offers two complete IELTS Listening and Reading tests in the real format: four parts or three passages, 40 questions and real timing, no marking until you submit, and an optional 25% extra time. Its questions never appear in practice, and only your first attempt at each test counts."),
                LE("في Listening يتكلم كل متحدث بصوت طبيعي خاص بلهجة بريطانية أو أمريكية، وتكتب إجابات الإكمال بنفسك مع الالتزام بحد الكلمات كما في الاختبار.",
                   "In Listening each speaker has their own natural British or American voice, and you type completion answers within the word limit, as in the test."),
                LE("إذا كان هدفك IELTS بُنيت أيامك من خطته، ويدخل فيها اختبار مستواك، وما كتبه لك مدرّبك في أيام 45 دقيقة فأكثر.",
                   "If your goal is IELTS, your days are built from its plan. Your level test joins them, and on days of 45 minutes or more, what your coach wrote for you."),
                LE("في Writing وSpeaking يقيّم المصحّح إجابتك على المعايير الأربعة ويعطيك Band لكل معيار وتصحيحات وإجابة بمستوى أعلى. اختبار Speaking كامل بأجزائه الثلاثة: أسئلة قصيرة، ثم بطاقة بدقيقة تحضير ودقيقتين حديث، ثم نقاش.",
                   "In Writing and Speaking the examiner marks your answer on the four criteria, with a band for each, corrections and a higher-band version. The Speaking test has all three parts: short questions, a cue card with one minute to prepare and two minutes to talk, then a discussion."),
                LE("في «أنا ثم تقدّمي ثم مهاراتي ومستواي» ترى ست مهارات ومستواك التقريبي في CEFR واقتراحًا لما تركّز عليه، وكم أنهيت من كل دورة في مستواك. القواعد والجمل لا تُحسب متقنة إلا بعد اختبار التثبيت. هذه تقديرات تعليمية وليست شهادات.",
                   "In Me › My progress › My skills and level you see six skills, your estimated CEFR level, a suggested focus, and how much of each course at your level you have done. Rules and sentences count as mastered only after their second check. These are learning estimates, not certificates."),
                LE("في «أنا ثم تقدّمي ثم الإنجازات» أوسمة للدورات لا تُنال بالنقاط، مثل إتقان القواعد الستين. والتقرير الأسبوعي يذكر كم شيئًا ثبت بعد أيام من تعلّمه.",
                   "In Me › My progress › Achievements there are course badges that points can't buy, such as mastering all sixty rules. The weekly report says how many things stayed, days after you learned them."),
                LE("«الدوري الأسبوعي» في «أنا ثم الأصدقاء والدوري» يضعك مع حتى 30 متعلّمًا في دوريك. تُحسب نقاط الأسبوع من الأحد إلى السبت بتوقيت الرياض؛ أول خمسة يصعدون، وفي المجموعات الكبيرة ينزل آخر خمسة.",
                   "The weekly league in Me › Friends and league places you with up to 30 learners in your tier. Points count from Sunday to Saturday, Riyadh time; the top five move up, and in bigger groups the bottom five move down.")
            ]
        ),
        .init(
            title: LE("المساعد الذكي ورصيده", "The AI assistant and its allowance"),
            icon: "sparkles",
            tint: AppTheme.accentTeal,
            pictures: [.talk],
            points: [
                LE("ميزات الذكاء الاصطناعي (المدرّس، مدرّبك وقراءته لنتائجك، الكتابة، الشرح، القصص، حلقة اليوم، تقييم النطق من صوتك، تحويل النصوص إلى دروس) تحتاج تسجيل الدخول والإنترنت.",
                   "AI features (live tutor, your coach and its reading of your results, writing, explanations, stories, daily episode, voice assessment, turning texts into lessons) need sign-in and an internet connection."),
                LE("لكل متعلّم رصيد يومي يظهر في «تدرّب ثم تكلّم مع المدرّس»، ويتجدد عند منتصف الليل بتوقيت الرياض. الإجابات المحفوظة مسبقًا والطلبات الفاشلة لا تُحسب.",
                   "Each learner has a daily allowance shown in Practice › Talk with the tutor; it renews at midnight Riyadh time. Cached answers and failed requests don't count."),
                LE("الدروس والمراجعة و«قلّد النطق» والاختبار التجريبي ودورات القواعد والكتابة تعمل دون إنترنت ولا تستهلك الرصيد. وتحتاج المكتبة إلى الإنترنت أول مرة لتنزيل الصوت، ولا تستهلك الرصيد.",
                   "Lessons, review, Imitate the pronunciation, the mock test and the grammar and writing courses work offline and don't use the allowance. The library needs the internet once to fetch a voice, and doesn't use the allowance."),
                LE("للمكالمة المباشرة رصيد يومي من الدقائق، وتنتهي المكالمة الواحدة بعد مدة محددة.",
                   "Live calls have a daily allowance of minutes, and each call ends after a set time.")
            ]
        ),
        .init(
            title: LE("المدرّس المباشر", "Live tutor"),
            icon: "phone.fill",
            tint: AppTheme.brand,
            pictures: [.call],
            points: [
                LE("من «تدرّب ثم تكلّم مع المدرّس» اختر «اتصل بمدرّسك». يسمعك ويرد بصوت طبيعي، ويعرف مستواك ودروسك والكلمات التي تتعثر فيها.",
                   "In Practice › Talk with the tutor, choose Call your tutor. The tutor hears you, answers in a natural voice and knows your level, lessons and the words you struggle with."),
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
            title: LE("مدرّبك", "Your coach"),
            icon: "chart.line.uptrend.xyaxis",
            tint: AppTheme.accentTeal,
            pictures: [.coach],
            points: [
                LE("بعد كل درس يكتب لك مدرّبك نصيحة قصيرة مبنية على إجاباتك في هذا الدرس، ليست جملًا جاهزة.",
                   "After each lesson the coach writes a short tip based on your answers in that lesson, not canned text."),
                LE("حين تنهي يومك يقرأ مدرّبك نتائجك، ويبحث عن السبب وراء أخطائك لا عن الخطأ وحده، ثم يكتب لك تدريبًا على هذا السبب، ويراجعه مرة ثانية قبل أن يصل إليك. يدخل التدريب في أيامك حتى تنجح فيه مرتين. ويعرف مدرّسك في المكالمة ما تعملان عليه اليوم.",
                   "When you finish your day, your coach reads your results and looks for the reason behind your mistakes, not only the mistake. It then writes practice for that reason and checks it a second time before you see it. The practice joins your days until you get it right twice. On a call, your tutor knows what you are working on."),
                LE("من بطاقة «مدرّبك يقول لك» في «اليوم»، أو من «أنا ثم تقدّمي ثم مدرّبك»، ترى كل ما يعرفه عنك. واكتب له ما يهمك: هدفك، أو موعد مقابلة، أو ما تحب أن تقرأ عنه. ولحذف ما قلته اسحب السطر، أو اختر «احذف» من إجراءات VoiceOver.",
                   "The Your coach says card in Today, or Me › My progress › Your coach, shows everything it knows about you. Write to it: your goal, the date of an interview, or what you like to read about. To delete something you said, swipe the line, or choose Delete from the VoiceOver actions."),
                LE("يحكم مدرّبك على نفسه أيضًا: إذا شرح لك بطريقة ولم تتحسن، جرّب طريقة أخرى. وإذا حللت تدريبه كاملًا من أول مرة، عرف أن السبب غير ذلك.",
                   "Your coach judges itself too: if one way of explaining didn't help, it tries another. If you get its practice right the first time, it knows the cause was something else."),
                LE("النظام يعرف التطبيق كله، لا الدروس وحدها: المحادثات والقصص والإملاء والألعاب والنبر والأخبار ونصوصك أنت، وأسئلة المقابلات ونماذج STEP إن كانت هدفك. يختار منها لأيامك، وما تفعله فيها من نفسك يُحسب لك ويغيّر أيامك القادمة. وترديد اللحظة نفسها وبرايل يدخلان بعد أن تجربهما مرة، لأنهما يحتاجان سماعة أو جهازًا.",
                   "The plan knows the whole app, not only the lessons: conversations, stories, dictation, games, stress, the news, your own texts, and interview questions or STEP tests if they are your goal. It chooses from all of them, and whatever you do on your own counts and changes your next days. Speaking along and braille join after you have tried them once, because they need earphones or a display."),
                LE("يقرأ مدرّبك مرة في اليوم على الأكثر، وفقط إذا كان لديك جديد. ودون إنترنت أو حساب تسير أيامك بقواعد التطبيق كما هي.",
                   "Your coach reads once a day at most, and only if there is something new. Without the internet or an account, your days follow the app's own rules as before.")
            ]
        ),
        .init(
            title: LE("قصص وحلقات وألعاب", "Stories, episodes and games"),
            icon: "gamecontroller.fill",
            tint: AppTheme.warning,
            pictures: [.games],
            points: [
                LE("«القصة التفاعلية» تكتب لك قصة من مستواك، وتختار أنت ما يحدث بعد كل مشهد.",
                   "Interactive story writes a story at your level, and you choose what happens after each scene."),
                LE("«حلقتك اليومية» حلقة صوتية قصيرة جديدة كل يوم لمستواك، مع أسئلة فهم.",
                   "Your daily episode is a new short audio episode for your level every day, with comprehension questions."),
                LE("الألعاب الصوتية تختبر الاستماع والمفردات بجولات سريعة من كلمات مستواك. ونتيجتها تُحسب في خطتك.",
                   "Audio games test listening and vocabulary in quick rounds from your level's words. Their result counts in your plan."),
                LE("يمكنك جعل التعليمات بالعربية دائمًا من «الإعدادات ثم إعدادات متقدمة».",
                   "You can keep instructions in Arabic from Settings › Advanced settings.")
            ]
        ),
        .init(
            title: LE("مكتبة الاستماع", "Listening library"),
            icon: "books.vertical.fill",
            tint: AppTheme.accentTeal,
            pictures: [.library],
            points: [
                LE("تجدها في «تدرّب ثم الاستماع»: بودكاست لكل مستوى، وكتب مسموعة، ومسلسل صوتي من مواسم، وأخبار اليوم مكتوبة بمستواك.",
                   "Find it in Practice › Listening: podcasts for every level, audiobooks, an audio drama in seasons, and today's news written at your level."),
                LE("أثناء الاستماع انقر أي جملة لترى كلماتها، وانقر أي كلمة لتعرف معناها وتضيفها إلى مراجعتك.",
                   "While listening, tap a sentence to see its words, and tap any word to get its meaning and add it to your review."),
                LE("يمكنك إضافة ضجيج غرفة أو شارع أو ناس يتكلمون، لتتعوّد على فهم الإنجليزية كما تُسمع في الواقع.",
                   "You can add the noise of a room, a street or people talking, to get used to English as it is heard in real life."),
                LE("«حوّل أي نص إلى درس»: ألصق مقالًا أو اختر ملفًا (PDF أو Word أو نصًا أو صورة صفحة)، فيصير درسًا مسموعًا بمستواك مع كلمات وأسئلة.",
                   "Turn any text into a lesson: paste an article or choose a file (PDF, Word, text or a picture of a page), and it becomes a spoken lesson at your level with words and questions."),
                LE("«الإعدادات ثم إعدادات متقدمة ثم تحديث المحتوى» يجلب الدروس والنصوص الجديدة والمصحّحة دون نسخة جديدة من التطبيق، ولا يمسّ تقدّمك.",
                   "Settings › Advanced settings › Content update brings new and corrected lessons and texts without a new version of the app, and leaves your progress as it is.")
            ]
        ),
        .init(
            title: LE("تعلّم والهاتف مقفل", "Learn with the phone locked"),
            icon: "lock.fill",
            tint: AppTheme.brand,
            pictures: [.audio],
            points: [
                LE("«دروس والهاتف مقفل» في «تدرّب ثم الاستماع»: تسمع المعنى، ثم لك لحظة لتتذكر الكلمة قبل أن تسمعها. تستمر والهاتف مقفل.",
                   "Audio lessons, in Practice › Listening: you hear the meaning and get a moment to recall the word before it is said. They continue with the phone locked."),
                LE("زر السماعة: ضغطة توقف أو تكمل، وضغطتان للجملة التالية، وثلاث لإعادة الجملة. إعادتها مرة ثانية تقرؤها ببطء.",
                   "Earphone button: one press pauses or resumes, two go to the next sentence, three repeat it. Repeating again reads it slowly."),
                LE("«بلا لمس»: تسمع الكلمة ثم نغمة قصيرة، فتقولها، فيخبرك إن أصبت. لا تحتاج إلى الشاشة إطلاقًا. إن لم يسمعك والهاتف مقفل فاترك قفله مفتوحًا.",
                   "Hands-free: you hear a word and a short tone, say it, and are told whether you got it. You never need the screen. If it doesn't hear you with the phone locked, leave it unlocked."),
                LE("«وضع السيارة»: ثلاثة أزرار كبيرة فقط. ابدأ الدرس قبل أن تتحرك.",
                   "Car mode: just three large buttons. Start the lesson before you drive."),
                LE("تجد أيضًا مجموعات من المفردات الأكثر استخدامًا في مستواك، عشر كلمات في كل درس صوتي.",
                   "You also find sets of the most-used words at your level, ten to an audio lesson."),
                LE("«دون إنترنت» في «الإعدادات»: ينزّل أصوات الدروس والحلقات لمستوى كامل.",
                   "Offline, in Settings: downloads the voices of a whole level's lessons and episodes.")
            ]
        ),
        .init(
            title: LE("النطق والطلاقة", "Pronunciation and fluency"),
            icon: "mouth.fill",
            tint: AppTheme.streak,
            pictures: [.sounds],
            points: [
                LE("«أصوات يصعب نطقها»: شرح لوضع اللسان والشفتين تحسه بيدك ونفَسك، ثم كلمتان متشابهتان تميّز بينهما، ثم تسجيل.",
                   "Hard sounds: how to place your tongue and lips, felt with your hand and breath, then two similar words to tell apart, then a recording."),
                LE("تقييم التسجيل يستمع إلى صوتك نفسه، لا إلى النص، ويخبرك أي صوت في أي كلمة يحتاج إلى تعديل وكيف. وهو تقدير تعليمي.",
                   "The assessment listens to your voice itself, not to a transcript, and says which sound in which word to change and how. It is an educational estimate."),
                LE("«النبر والنغمة والكلام السريع»: لماذا تُسمع gonna بدل going to، وأي كلمة تُقال أقوى.",
                   "Stress, tune and fast speech: why going to sounds like gonna, and which word is said more strongly."),
                LE("حين تتكلم يكتب التطبيق ما سمعه، وقد يخطئ السمع. لذلك لا يُحسب عليك اسم كُتب بشكل آخر، ولا كلمة تعثرت مرة واحدة. ويُغلق الميكروفون وحده حين تتحقق من إجابتك أو تنتقل أو تخرج من التطبيق.",
                   "When you speak, the app writes down what it heard, and it can mishear. So a name written another way is not held against you, nor is a word that went wrong once. The microphone closes by itself when you check your answer, move on or leave the app."),
                LE("«دقيقة بلا توقف» تقيس سرعتك وصمتك من التسجيل، و«صوتي كل شهر» يحفظ على جهازك تسجيلًا للنص نفسه لتسمع الفرق.",
                   "One minute non-stop measures your speed and pauses from the recording, and My voice each month keeps a recording of the same text on your device so you hear the difference.")
            ]
        ),
        .init(
            title: LE("كلمات ومهن وبرايل", "Words, jobs and braille"),
            icon: "signpost.right.and.left.fill",
            tint: AppTheme.brandSecondary,
            pictures: [.careers],
            points: [
                LE("في «تدرّب ثم القواعد والكلمات»: القراءة من الصفر، وآلاف الكلمات الشائعة داخل عبارات جاهزة، والأفعال المركبة والتعابير، والقواعد بالمقارنة مع العربية.",
                   "In Practice › Grammar and words: reading from zero, thousands of common words inside ready phrases, phrasal verbs and idioms, and grammar compared with Arabic."),
                LE("مسارات مهنية: الأعمال والصحة والتقنية والسفر، ومواقف متقدمة مثل التفاوض والعروض. كل درس فيه حوار وعبارات وتمثيل موقف مع المدرّس.",
                   "Career tracks: business, health care, technology, travel, and advanced situations such as negotiating and presenting. Each lesson has a dialogue, phrases and a role-play with the tutor."),
                LE("نماذج STEP كاملة للتدريب كتبناها نحن على شكل الاختبار، وليست أسئلة من اختبارات سابقة.",
                   "Full STEP practice forms, written by us in the test's format; they are not questions from past tests."),
                LE("«القراءة بنقاط برايل الإنجليزية» في «تدرّب ثم القراءة» تشرح الاختصارات في برايل الإنجليزي الموحد نقطة نقطة.",
                   "English braille, in Practice › Reading, explains Unified English Braille contractions dot by dot."),
                LE("في «الدروس»: بعد كل وحدة اختبار إتقان بأسئلة جديدة تعيده بعد مدة لتتأكد أنك لم تنسَ، وفي نهاية المستوى مشروع: مكالمة وقصة وكتابة. يأتيان في أيامك في وقتهما، ويمكنك فتحهما من هنا متى شئت.",
                   "In Lessons: each unit ends with a mastery test with new questions, retaken later to be sure you still know it; each level ends with a project: a call, a story and writing. They come in your days at the right time, and you can open them here whenever you like.")
            ]
        ),
        .init(
            title: LE("سيري والأداة والساعة", "Siri, widget and watch"),
            icon: "square.grid.2x2.fill",
            tint: AppTheme.success,
            pictures: [],
            points: [
                LE("قل لسيري: «ابدأ مراجعتي في EnglishNova»، أو «اتصل بمدرّسي»، أو «شغّل درسًا صوتيًا»، أو «ابدأ يومي»، أو «كلمة اليوم».",
                   "Tell Siri “Start my review in EnglishNova”, “Call my teacher”, “Play an audio lesson”, “Start my day” or “Word of the day”."),
                LE("أداة «كلمة اليوم» للشاشة الرئيسية وشاشة القفل تعرض كلمة جديدة كل يوم وما بقي من يومك.",
                   "The Word of the day widget, for the Home and Lock Screen, shows a new word each day and what is left of your day."),
                LE("تطبيق الساعة مستقل ويُثبَّت وحده: كلمة اليوم، وجولة سريعة من عشر كلمات.",
                   "The watch app is separate and installed on its own: the word of the day and a quick round of ten words.")
            ]
        ),
        .init(
            title: LE("مع الأصدقاء، وأين أنت بصدق", "With friends, and where you really are"),
            icon: "person.3.fill",
            tint: AppTheme.gold,
            pictures: [.friends, .board],
            points: [
                LE("«مجموعات الأصدقاء» في «أنا ثم الأصدقاء والدوري»: أنشئ مجموعة وأرسل رمزها، ولكم هدف أسبوعي مشترك تجمعون نقاطه معًا.",
                   "Friend groups, in Me › Friends and league: create a group and share its code; you have one weekly goal you reach together."),
                LE("«أين أنا بصدق؟» يعرض الكلمات التي أتقنتها حقًا، والتي توشك أن تنساها، وموعد إنهاء مستواك بسرعتك الحالية. إن لم تكفِ البيانات يقول ذلك.",
                   "Where am I, honestly? shows the words you have truly mastered, those you are about to forget, and when you will finish your level at your current pace. If there isn't enough data, it says so."),
                LE("«شهاداتي»: شهادة إتمام لكل مستوى تنهي معظم دروسه، وتُحسب فيها الوحدات التي تجاوزتها باختبارها، برمز يتحقق منه أي شخص. ليست شهادة رسمية معتمدة.",
                   "My certificates: a completion certificate for each level once you finish nearly all its lessons, counting units you skipped by passing their test, with a code anyone can check. It is not an official qualification.")
            ]
        ),
        .init(
            title: LE("VoiceOver واختصارات الوصول", "VoiceOver and access shortcuts"),
            icon: "accessibility",
            tint: AppTheme.success,
            pictures: [],
            points: [
                LE("النقر المزدوج بإصبعين (Magic Tap) يعيد صوت السؤال في الدروس، ويبدأ التسجيل أو يوقفه في «قلّد النطق».",
                   "A two-finger double-tap (Magic Tap) replays the question audio in lessons and starts or stops recording in Imitate the pronunciation."),
                LE("إيماءة الرجوع (حرف Z بإصبعين) تسأل قبل الخروج من الدرس أو الاختبار. ومكانك في الدرس محفوظ.",
                   "The escape gesture (two-finger Z) asks before leaving a lesson or test. Your place in a lesson is saved."),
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
            pictures: [.privacy],
            points: [
                LE("يمكنك التعلّم دون حساب. الحساب (بريد أو Google) يحفظ تقدّمك ويتيح المساعد الذكي.",
                   "You can learn without an account. An account (email or Google) keeps your progress and enables the AI assistant."),
                LE("عند تسجيل الدخول بـ Google يتحقق خادم EnglishNova من الرمز قبل إنشاء الجلسة، ويُربط بحسابك الموجود إن كان البريد نفسه.",
                   "With Google sign-in, the EnglishNova server verifies the token before creating a session and links it to your existing account if the email matches."),
                LE("التذكيرات تُخطط على جهازك بحسب تقدّمك، وإذا تركت يومك في منتصفه ذكّرتك بما بقي منه. وتتوقف تلقائيًا بعد أسبوعين بلا دراسة. راجع سياسة الخصوصية لمعرفة ما يُرسل وما يبقى على جهازك.",
                   "Reminders are planned on your device from your progress, and if you leave a day half done they tell you what is left of it. They stop automatically after two quiet weeks. See the Privacy Policy for what is sent and what stays on your device."),
                LE("«الإعدادات ثم الخصوصية» تتحكم فيها بذاكرة المدرّس والتخصيص وملخّصات المكالمات، وتحذف ما حُفظ عنك، ومنه ما يعرفه مدرّبك.",
                   "Settings › Privacy lets you control tutor memory, personalisation and call summaries, and delete what was kept, including what your coach knows."),
                LE("إذا واجهت مشكلة: «الإعدادات ثم الدليل والمساعدة ثم التشخيص والدعم» ثم «أرسل تقرير التشخيص»، وأرسل رمز التقرير للدعم على X ‎@x_Abdulla0.",
                   "If something goes wrong: Settings › Guide and help › Diagnostics and support › Send the diagnostics report, then send the report code to support on X @x_Abdulla0.")
            ]
        )
    ] }
}
