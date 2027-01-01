import SwiftUI

/// Four questions, a look at the day they make, and the first lesson starts. Each step is its own
/// screen (no swipe paging), so VoiceOver and Switch Control users always
/// know where they are and can go back with a visible button.
struct OnboardingView: View {
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var reminderService: StudyReminderService
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var step = 0
    /// Nil: the learner doesn't know, and the level test opens first.
    @State private var level: CEFRLevel? = .a0
    @State private var pathway: LearningPathwayID = .foundations
    @State private var minutes = 30
    @State private var count = 5
    @State private var days = StudyWeek.standardDays(5)
    @State private var reminderOn = false
    @State private var reminderTime = Calendar.current.date(from: DateComponents(hour: 19, minute: 0)) ?? .now
    @State private var saving = false
    @AccessibilityFocusState private var atTop: Bool

    private let last = 5
    private let minuteOptions = [10, 15, 30, 45, 60, 90, 120, 240]

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                if step > 0, step < last {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(LfE("السؤال %@ من %@", "Question %@ of %@", "\(step)", "\(last - 1)"))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        ProgressView(value: Double(step), total: Double(last - 1))
                            .tint(AppTheme.brand)
                            .accessibilityHidden(true)
                    }
                }

                ScrollView {
                    Group {
                        switch step {
                        case 0: welcome
                        case 1: goal
                        case 2: levelStep
                        case 3: timeStep
                        case 4: daysStep
                        default: preview
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(reduceMotion ? .identity : .opacity)
                }

                PrimaryButton(title: buttonTitle, systemImage: "arrow.forward", isLoading: saving) { advance() }
                    .accessibilityIdentifier("onboarding.next")
            }
            .padding(AppTheme.screenPadding)
            .screenBackground()
            .toolbar {
                if step > 0 {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            move(to: step - 1)
                        } label: {
                            Label(LE("رجوع", "Back"), systemImage: "chevron.backward")
                        }
                    }
                }
            }
            .accessibilityAction(.escape) { if step > 0 { move(to: step - 1) } }
        }
    }

    private var buttonTitle: String {
        if step == 0 { return LE("لنبدأ", "Let's start") }
        if step < last { return L("متابعة") }
        return level == nil ? LE("ابدأ اختبار مستواي", "Start my level test") : LE("ابدأ أول درس", "Start my first lesson")
    }

    // MARK: - Steps

    private var welcome: some View {
        VStack(spacing: 22) {
            CelebrationView(systemImage: "character.book.closed.fill", tint: AppTheme.brand, size: 110)
                .frame(maxWidth: .infinity)
            Text(L("تعلّم الإنجليزية بخطوات واضحة"))
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            Text(LE("كل يوم زر واحد يقودك خطوة بعد خطوة. أربعة أسئلة قصيرة، ثم يبدأ أول درس.",
                    "One button a day leads you step by step. Four short questions, then your first lesson starts."))
                .font(.title3)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
        .padding(.top, 20)
    }

    private var goal: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading(LE("لماذا تتعلم الإنجليزية؟", "Why are you learning English?"),
                    LE("نرتّب لك الأولويات بحسب هدفك. يمكنك تغييره لاحقًا.", "We order your priorities around your goal. You can change it later."))
            ForEach(LearningPathwayID.allCases) { item in
                OptionRow(title: item.titleAr, systemImage: item.systemImage, selected: pathway == item) { pathway = item }
            }
        }
    }

    private var levelStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading(L("من أين تريد أن تبدأ؟"), LE("اختر الأقرب إليك. يمكنك تغييره متى شئت.", "Choose the closest one. You can change it at any time."))
            OptionRow(title: LE("لا أعرف مستواي", "I don't know my level"), detail: LE("اختبار من 10 إلى 15 دقيقة يحدده لك", "A test of 10 to 15 minutes finds it for you"),
                      systemImage: "questionmark.circle.fill", selected: level == nil) { level = nil }
            ForEach(CEFRLevel.allCases) { item in
                OptionRow(title: "\(item.rawValue) • \(item.titleAr)", detail: item.summaryAr, systemImage: nil, selected: level == item) { level = item }
            }
        }
    }

    private var timeStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading(LE("كم دقيقة في اليوم؟", "How many minutes a day?"),
                    LE("القليل كل يوم أفضل من الكثير مرة واحدة. ومدة المستوى تقدير لستين درسًا.", "A little every day beats a lot once in a while. The time for a level is an estimate for sixty lessons."))
            ForEach(minuteOptions, id: \.self) { value in
                OptionRow(title: LE(ArabicCount.minutes(value), "\(value) minutes"), detail: pathway == .academicIELTS ? Self.detail(value) : Self.detail(value) + "\n" + LfE("المستوى في نحو %@", "A level in about %@", RoadAhead.levelTime(minutes: value, days: days, level: level ?? .a1)), systemImage: "clock.fill", selected: minutes == value) { minutes = value }
            }
        }
    }

    private var daysStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading(LE("كم يومًا في الأسبوع؟", "How many days a week?"),
                    LE("أيام الراحة لا تقطع سلسلتك، وما يفوتك لا يتراكم عليك.", "Days off don't break your streak, and what you miss doesn't pile up."))
            ForEach(3...7, id: \.self) { value in
                OptionRow(title: LE(ArabicCount.phrase(value, one: "يوم", two: "يومان", few: "أيام", many: "يومًا"), "\(value) days"), detail: weekDetail(value), systemImage: nil, selected: count == value) {
                    count = value
                    days = StudyWeek.standardDays(value)
                }
            }
            if count < 7 {
                DisclosureGroup(LE("اختر الأيام بنفسك", "Choose the days yourself")) {
                    VStack { DayPicker(days: Binding(get: { days }, set: { days = $0; count = min(7, max(3, $0.count)) })) }.padding(.top, 8)
                }
                .font(.headline)
            }
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading(LfE("يومك %@، وفيه %@", "Your day: %@, in %@", LE(ArabicCount.minutes(dayMinutes), "\(dayMinutes) minutes"), LE(ArabicCount.steps(parts.count), "\(parts.count) steps")),
                    level == nil ? LE("نبدأ باختبار مستواك، ثم يجهز يومك عليه.", "We start with your level test, and your day is built on it.") : LE("هكذا يبدأ، ثم تختار نتائجك ما بعده.", "This is how it starts; your results choose what follows."))
            InfoCard(title: LE("خطوات يومك", "The steps of your day"), systemImage: "list.number") {
                ForEach(Array(parts.enumerated()), id: \.offset) { index, part in Text(verbatim: "\(index + 1). \(part)") }
            }
            if pathway != .academicIELTS {
                InfoCard(title: LE("إلى أين تصل بهذا الوقت؟", "Where does this take you?"), systemImage: "map.fill", tint: AppTheme.accentTeal) {
                    Text(LfE("تنهي مستوى كاملًا في نحو %@، وتتغير المدة بسرعتك أنت.", "You finish a whole level in about %@. It changes with your own pace.", RoadAhead.levelTime(minutes: minutes, days: days, level: level ?? .a1)))
                    if minutes < 15 {
                        Text(LfE("وبخمس دقائق أخرى كل يوم يصير نحو %@. يمكنك زيادتها متى شئت.", "With five more minutes a day it is about %@. You can add them at any time.", RoadAhead.levelTime(minutes: 15, days: days, level: level ?? .a1)))
                    }
                }
            }
            Toggle(isOn: $reminderOn) { Label(LE("ذكّرني في أيام دراستي", "Remind me on my study days"), systemImage: "bell.fill").font(.headline) }
                .padding()
                .background(AppTheme.cardSurface, in: RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius))
            if reminderOn {
                DatePicker(LE("وقت التذكير", "Reminder time"), selection: $reminderTime, displayedComponents: .hourAndMinute).padding(.horizontal)
            }
            Text(LE("لا تحتاج إلى حساب لتبدأ. وإذا أنشأت حسابًا لاحقًا حُفظ تقدّمك، وصار لك مدرّب يقرأ نتائجك ويوجّه أيامك.", "You don't need an account to begin. If you create one later, your progress is saved and you get a coach who reads your results and guides your days."))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var dayMinutes: Int { pathway == .academicIELTS ? max(IELTSBandSixEngine.minimumDailyMinutes, minutes) : minutes }

    /// The parts of a day of this length, in the learner's words.
    private var parts: [String] {
        if pathway == .academicIELTS {
            return [LE("درس من مستواك", "A lesson at your level"), LE("كلمات", "Words"), LE("استماع وقراءة IELTS", "IELTS listening and reading"), LE("كتابة ومحادثة", "Writing and speaking"), LE("تصحيح أخطائك", "Correcting your mistakes")]
        }
        var seen = Set<String>()
        return PlanRulesStore.current().slots(for: minutes).slots.compactMap { slot -> String? in
            switch slot.role {
            case .review, .words: return LE("كلمات تراجعها وأخرى جديدة", "Words to review, and new ones")
            case .lesson: return LE("درس من مستواك", "A lesson at your level")
            case .mistakes, .recheck: return LE("ما أخطأت فيه حتى تتقنه", "What you missed, until you master it")
            case .language, .sentences: return LE("قواعد أو كتابة", "Grammar or writing")
            case .turn: return LE("استماع يومًا، وقواعد أو كتابة في اليوم التالي", "Listening one day, grammar or writing the next")
            case .input, .listen, .read, .fun: return LE("استماع وقراءة", "Listening and reading")
            case .pronounce, .speak, .say, .apply: return LE("كلام بصوتك", "Speaking aloud")
            case .tutor: return LE("مكالمة مع المدرّس، إن أردت", "A call with the tutor, if you like")
            case .recall: return LE("درس اليوم من ذاكرتك", "Today's lesson from memory")
            }
        }
        .filter { seen.insert($0).inserted }
    }

    private func heading(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($atTop)
            Text(subtitle)
                .foregroundStyle(.secondary)
        }
        .padding(.bottom, 4)
    }

    private static func detail(_ value: Int) -> String {
        switch value {
        case ...10: return LE("خفيف: كلمات ونصف درس وجملتان بصوتك", "Light: words, half a lesson and two sentences aloud")
        case ...15: return LE("كلمات ودرس وجملتان بصوتك", "Words, a lesson and two sentences aloud")
        case ...30: return LE("الأنسب لأكثر الناس", "Best for most people")
        case ...45: return LE("درس وقواعد واستماع وكلام", "A lesson, grammar, listening and speaking")
        case ...60: return LE("أكثر المهارات في يوم واحد", "Most skills in one day")
        case ...90: return LE("المهارات كلها، بوقفة قصيرة", "All the skills, with a short break")
        case ...120: return LE("جلستان بينهما استراحة", "Two sessions with a rest between them")
        default: return LE("أربع جلسات بينها استراحات", "Four sessions with rests between them")
        }
    }

    private func weekDetail(_ value: Int) -> String {
        switch value {
        case 7: return LE("ستة أيام دراسة، ويوم مراجعة خفيف", "Six study days and a light review day")
        case 6: return LE("خمسة أيام دراسة، ويوم مراجعة خفيف، ويوم راحة", "Five study days, a light review day and a day off")
        case 5: return LE("خمسة أيام دراسة، ومراجعة خفيفة إن أردت في السادس", "Five study days, and a light review on a sixth if you like")
        default: return LE("أيام دراسة تتخللها راحة", "Study days with rest between them")
        }
    }

    // MARK: - Flow

    private func move(to newStep: Int) {
        if reduceMotion { step = newStep } else { withAnimation(.easeInOut(duration: 0.2)) { step = newStep } }
        Task { atTop = true }
    }

    private func advance() {
        guard !saving else { return }
        if step < last {
            move(to: step + 1)
            return
        }
        saving = true
        Task {
            settings.dailyGoalMinutes = minutes
            settings.chooseDays(days)
            settings.selectLearningPathway(pathway)
            WhatsNew.markSeen()
            FirstWeek.begin()
            if reminderOn {
                let parts = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
                let hour = parts.hour ?? 19
                let minute = parts.minute ?? 0
                settings.reminderHour = hour
                settings.reminderMinute = minute
                settings.reminderEnabled = await reminderService.requestAndSchedule(hour: hour, minute: minute)
            }
            // The first lesson opens by itself; without a level, the test does.
            AppRouter.shared.waiting = level == nil ? .placement : .plan
            await session.completeOnboarding(name: session.displayName, level: level ?? .a0)
            saving = false
        }
    }
}

/// A large selectable row used by onboarding choices.
private struct OptionRow: View {
    let title: String
    var detail: String? = nil
    let systemImage: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.headline)
                        .foregroundStyle(selected ? .white : AppTheme.brand)
                        .frame(width: 38, height: 38)
                        .background(selected ? AnyShapeStyle(AppTheme.brand) : AnyShapeStyle(AppTheme.brand.opacity(0.12)),
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    if let detail {
                        Text(detail).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? AppTheme.brand : .secondary)
                    .accessibilityHidden(true)
            }
            .padding(14)
            .frame(minHeight: AppTheme.minimumTapHeight)
            .background(AppTheme.cardSurface, in: RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius, style: .continuous)
                    .stroke(selected ? AppTheme.brand : .clear, lineWidth: 2)
            )
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}
