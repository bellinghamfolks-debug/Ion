import SwiftUI

/// The next three months at the learner's own pace.
struct RoadAheadView: View {
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var session: UserSession
    @EnvironmentObject private var settings: AppSettings
    @State private var road: RoadAhead?

    var body: some View {
        List {
            if let road {
                Section {
                    Text(LfE("سرعتك %@ درس في الأسبوع.", "Your pace is %@ lessons a week.", String(format: "%.1f", road.lessonsPerWeek))).font(.headline)
                    Text(road.isMeasured ? LE("حسبناها من دروسك في آخر أربعة أسابيع. تتغير مع كل يوم تدرسه.", "Worked out from your lessons in the last four weeks. It changes with every day you study.")
                                         : LE("هذا تقدير من الوقت الذي اخترته. يصبح أدق بعد ثلاثة دروس.", "An estimate from the time you chose. It becomes more exact after three lessons."))
                        .foregroundStyle(.secondary)
                }
                ForEach(RoadAhead.Span.allCases, id: \.rawValue) { span in
                    let stops = road.stops.filter { $0.span == span }
                    if !stops.isEmpty {
                        Section(span.title) {
                            ForEach(stops) { stop in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(stop.text)
                                    if let when = stop.when { Text(when).font(.caption).foregroundStyle(.secondary) }
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                }
                Section {
                    Text(LE("لا تحتاج إلى حفظ شيء من هذا. كل خطوة تدخل في يومها وحدها، والخطة تتغير إن غبت أو أسرعت.", "You don't need to remember any of this. Each step joins its own day, and the plan changes if you are away or go faster."))
                        .font(.footnote)
                }
            } else {
                ProgressView(LE("جارٍ الحساب", "Working it out"))
            }
        }
        .diagnosticsScreen("Road")
        .navigationTitle(LE("طريقك القادم", "The road ahead"))
        .task {
            let progress = await container.progressRepository.snapshot(), cards = await container.vocabularyRepository.allCards()
            let course = (try? await container.courseRepository.catalog())?.levels.first { $0.level == session.selectedLevel }
            let rules = await LibraryStore.shared.grammar().map(\.id)
            road = RoadAhead.make(course: course, progress: progress, cards: cards, rules: rules, week: settings.week, minutes: settings.effectiveDailyGoalMinutes)
        }
    }
}

extension RoadAhead.Span {
    var title: String {
        switch self {
        case .week: return LE("هذا الأسبوع", "This week")
        case .month: return LE("هذا الشهر", "This month")
        case .quarter: return LE("خلال ثلاثة أشهر", "Within three months")
        }
    }
}

extension RoadAhead.Stop {
    var when: String? {
        guard let date else { return nil }
        func day(_ date: Date) -> String { date.formatted(date: .abbreviated, time: .omitted) }
        guard let latest else { return LfE("قرابة %@", "Around %@", day(date)) }
        return LfE("بين %@ و%@", "Between %@ and %@", day(date), day(latest))
    }

    var text: String {
        switch kind {
        case .lessons(let count): return LfE("دروس جديدة: %@", "New lessons: %@", "\(count)")
        case .unit(let ar, let en): return LfE("تنهي وحدة «%@»", "You finish the unit “%@”", LE(ar, en))
        case .words(let count): return LfE("كلمات تعود إلى مراجعتك: %@", "Words that come back to your review: %@", "\(count)")
        case .rules(let count): return LfE("قواعد نتأكد من بقائها: %@", "Rules we make sure of: %@", "\(count)")
        case .review(let weekday): return LfE("يوم المراجعة الخفيف: %@", "The light review day: %@", StudyWeek.name(weekday))
        case .measure: return LE("قياس جديد لمستواك", "Your level is measured again")
        case .project(let level): return LfE("تنهي دروس %@ وتبدأ مشروعه", "You finish the lessons of %@ and start its project", level)
        case .levelTest(let level): return LfE("اختبار الانتقال من %@", "The test that takes you on from %@", level)
        case .level(let level, let part): return LfE("تكون قد أنهيت %@٪ من دروس %@", "You will have finished %@% of the lessons of %@", "\(Int((part * 100).rounded()))", level)
        }
    }
}
