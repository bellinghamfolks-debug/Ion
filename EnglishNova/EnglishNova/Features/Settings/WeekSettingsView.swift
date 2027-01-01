import SwiftUI

/// The learner's time: how long a day, which days, the light day, the level and the goal.
struct WeekSettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var progressSync: ProgressSyncService

    private var isExam: Bool { settings.selectedLearningPathway == .academicIELTS }

    var body: some View {
        Form {
            Section {
                Stepper(LfE("كل يوم: %@", "Every day: %@", LE(ArabicCount.minutes(settings.effectiveDailyGoalMinutes), "\(settings.effectiveDailyGoalMinutes) minutes")),
                        value: minutes, in: isExam ? 180...240 : 5...240, step: 5)
                    .accessibilityIdentifier("week.minutes")
            } footer: {
                Text(isExam ? L("مسار IELTS 6.0 يحافظ على 180 دقيقة يوميًا على الأقل، لذلك لا يعمل الاختصار داخله.") : LE("يتغير يومك فورًا، وما أنجزته يبقى.", "Your day changes at once, and what you finished stays.") + " "
                     + LfE("بهذا الوقت تنهي مستوى من ستين درسًا في نحو %@.", "With this much time a level of sixty lessons takes about %@.", RoadAhead.levelTime(minutes: settings.effectiveDailyGoalMinutes, days: settings.week.days, level: session.selectedLevel)))
            }

            Section {
                DayPicker(days: Binding(get: { settings.week.days }, set: { settings.chooseDays($0) }))
            } header: {
                Text(LE("أيام الدراسة", "Study days"))
            } footer: {
                Text(LE("الأيام التي لا تختارها راحة، ولا تقطع سلسلتك.", "The days you leave out are days off, and don't break your streak."))
            }

            Section {
                Toggle(LE("يوم المراجعة الأسبوعي", "Weekly review day"), isOn: $settings.weeklyReview)
                if settings.weeklyReview {
                    Picker(LE("في أي يوم؟", "On which day?"), selection: review) {
                        Text(LE("بلا يوم", "None")).tag(0)
                        ForEach(1...7, id: \.self) { Text(StudyWeek.name($0)).tag($0) }
                    }
                }
            } footer: {
                Text(LE("يوم خفيف لا جديد فيه: يثبّت ما تعلمته ويقيسه.", "A light day with nothing new: it fixes what you learned and measures it."))
            }

            Section {
                Picker(LE("مستواي الحالي", "My current level"), selection: $session.selectedLevel) {
                    ForEach(CEFRLevel.allCases) { level in Text("\(level.rawValue) • \(level.titleAr)").tag(level) }
                }
                .onChange(of: session.selectedLevel) { _, _ in
                    Task {
                        await session.save()
                        _ = await progressSync.push(showFeedback: false)
                    }
                }
                NavigationLink { LearningPathwaysView() } label: { LabeledContent(LE("هدفي", "My goal"), value: settings.selectedLearningPathway.titleAr) }
            }
        }
        .diagnosticsScreen("Week")
        .navigationTitle(LE("يومي وأسبوعي", "My day and week"))
    }

    private var minutes: Binding<Int> {
        Binding(get: { settings.effectiveDailyGoalMinutes }, set: { settings.dailyGoalMinutes = isExam ? max(IELTSBandSixEngine.minimumDailyMinutes, $0) : $0 })
    }

    private var review: Binding<Int> {
        Binding(get: { settings.week.review ?? 0 }, set: { value in
            if value == 0 { settings.weeklyReview = false } else { settings.reviewDay = value }
        })
    }
}

/// The seven days, each on or off.
struct DayPicker: View {
    @Binding var days: Set<Int>

    var body: some View {
        // The week here begins on Sunday, as the calendar does.
        ForEach(1...7, id: \.self) { day in
            Toggle(StudyWeek.name(day), isOn: Binding(get: { days.contains(day) }, set: { on in
                var next = days
                if on { next.insert(day) } else { next.remove(day) }
                if next.count >= 1 { days = next }
            }))
        }
    }
}
