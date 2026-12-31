import Foundation

/// Plans the next two weeks of study reminders. The first one speaks to the
/// learner's real situation (streak at risk, reviews due, the next lesson);
/// later ones rotate short, varied nudges. Nothing is planned for a day the
/// learner has already studied, and reminders stop after two quiet weeks
/// instead of nagging forever.
enum ReminderPlanner {
    struct Context: Equatable {
        var hour: Int
        var minute: Int
        var studiedToday: Bool
        var streak: Int
        var dueReviews: Int
        var openMistakes: Int
        var nextLessonTitle: String?
        /// Eight weeks since the last level test. Said once a week, not every day.
        var measureDue = false
        /// Weekdays the learner keeps free (1 is Sunday). Nothing is said on them.
        var freeDays: Set<Int> = []
        /// Minutes left of a day that was begun and not finished.
        var minutesLeft: Int?
    }

    struct Reminder: Equatable {
        let date: Date
        let title: String
        let body: String
    }

    static let horizonDays = 14

    static func plan(_ context: Context, now: Date = .now, calendar: Calendar = .current) -> [Reminder] {
        var reminders: [Reminder] = []
        for offset in 0..<horizonDays {
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)),
                  let fire = calendar.date(bySettingHour: context.hour, minute: context.minute, second: 0, of: day),
                  fire > now else { continue }
            if offset == 0 && context.studiedToday { continue }
            if context.freeDays.contains(calendar.component(.weekday, from: day)) { continue }
            var text = reminders.isEmpty ? personalized(context) : rotating(index: offset)
            if offset == 0, let left = context.minutesLeft {
                text = (LE("نكمل يومك؟", "Shall we go on with your day?"), LfE("بقي منه %@، ونبدأ من حيث توقفت.", "%@ left, from where you stopped.", LE(ArabicCount.minutes(left), "\(left) minutes")))
            }
            reminders.append(Reminder(date: fire, title: text.title, body: text.body))
        }
        return reminders
    }

    static func personalized(_ context: Context) -> (title: String, body: String) {
        if context.measureDue {
            return (LE("نقيس تقدمك اليوم", "Today we measure your progress"),
                    LE("اختبار مستواك في خطوات يومك، وستسمع ما الذي تغيّر.", "Your level test is among today's steps, and you will hear what changed."))
        }
        if context.streak >= 2 {
            return (LfE("سلسلتك %@ أيام", "Your %@-day streak", "\(context.streak)"),
                    LE("جلسة قصيرة اليوم تحافظ عليها.", "A short session today keeps it going."))
        }
        if context.dueReviews > 0 {
            return (LE("حان وقت المراجعة", "Time to review"),
                    LfE("%@ عناصر تنتظر مراجعة سريعة قبل أن تُنسى.", "%@ items are ready for a quick review before they fade.", "\(context.dueReviews)"))
        }
        if context.openMistakes > 0 {
            return (LE("أخطاؤك تنتظرك", "Your mistakes are waiting"),
                    LfE("صحّح %@ أسئلة أخطأت فيها سابقًا.", "Fix %@ items you missed before.", "\(context.openMistakes)"))
        }
        if let title = context.nextLessonTitle, !title.isEmpty {
            return (LE("درسك التالي جاهز", "Your next lesson is ready"), title)
        }
        return rotating(index: 0)
    }

    static func rotating(index: Int) -> (title: String, body: String) {
        let options: [(String, String)] = [
            (LE("موعد إنجليزيتك اليوم", "Your English time"), LE("خمس دقائق تكفي لخطوة جديدة.", "Five minutes is enough for a new step.")),
            (LE("يومك جاهز", "Your day is ready"), LE("زر واحد يقودك خطوة بعد خطوة.", "One button leads you step by step.")),
            (LE("قل جملة بالإنجليزية", "Say a sentence in English"), LE("جرّب مدرّب النطق لدقيقتين.", "Try the pronunciation coach for two minutes.")),
            (LE("يومك ينتظرك", "Your day is waiting"), LE("اختيرت خطواته من نتائجك.", "Its steps were chosen from your results.")),
            (LE("اكتب ثلاث جمل من ذاكرتك", "Write three sentences from memory"), LE("دون خيارات جاهزة، وسترى الجواب وسببه.", "Nothing to choose from, and you see the answer and the reason.")),
            (LE("كلمة اليوم بانتظارك", "Your word of the day"), LE("تعلّم كلمة واحدة واستخدمها في جملة.", "Learn one word and use it in a sentence."))
        ]
        let item = options[abs(index) % options.count]
        return (item.0, item.1)
    }
}
