#if DEBUG
import Foundation

/// The pictures in the user guide are taken from the app itself. A simulator run (EnglishNovaUITests/GuideScreenshots)
/// starts the app with ENGLISHNOVA_GUIDE set, and it fills itself with an example learner so that no screen is empty.
/// Nothing leaves the device in that run, and none of this is compiled into a release.
@MainActor
enum GuideShots {
    nonisolated static let language = ProcessInfo.processInfo.environment["ENGLISHNOVA_GUIDE"]
    nonisolated static var isOn: Bool { language != nil }
    private static var english: Bool { language == "en" }

    /// Before any shared object reads what is stored.
    static func setUp() {
        guard isOn else { return }
        let defaults = UserDefaults.standard
        defaults.set(english ? "en" : "ar", forKey: "ui.language")
        defaults.set(WhatsNew.version, forKey: WhatsNew.key)
        defaults.set(true, forKey: FirstWeek.allKey)
        defaults.set(try? JSONEncoder().encode(guide), forKey: "coach.guide")
    }

    static func fill(_ container: AppContainer) async {
        guard isOn else { return }
        // What an earlier run saved is read first, or it would come back over what is set here.
        await container.settings.ready()
        guard isOn, ProcessInfo.processInfo.environment["ENGLISHNOVA_GUIDE_NEW"] != "1" else {
            if isOn {
                container.settings.interfaceLanguage = english ? .english : .arabic
                await container.session.importSnapshot(SessionSnapshot(hasCompletedOnboarding: false, displayName: "", selectedLevel: .a0, points: 0, streak: 0))
            }
            return
        }
        let settings = container.settings
        settings.interfaceLanguage = english ? .english : .arabic
        settings.dailyGoalMinutes = 45
        settings.selectLearningPathway(.dailyFluency)
        settings.chooseDays([1, 2, 3, 4, 5])

        let now = Date()
        func ago(_ days: Double, _ hours: Double = 2) -> Date { now.addingTimeInterval(-days * 86_400 - hours * 3_600) }
        guard let catalog = try? await container.courseRepository.catalog() else { return }
        let lessons = catalog.levels.first { $0.level == .a2 }?.units.flatMap(\.lessons) ?? []
        var progress = UserProgressSnapshot()
        progress.testedOutLevels = [.a0, .a1]
        for (index, lesson) in lessons.prefix(11).enumerated() {
            let date = ago(Double(16 - index) * 1.4), score = [0.92, 0.84, 0.78, 0.95, 0.88][index % 5]
            progress.lessons[lesson.id] = LessonProgress(lessonID: lesson.id, completedAt: date, bestScore: score, attempts: 1, earnedPoints: 60)
            progress.lessonReviews[lesson.id] = LessonReviewState(lessonID: lesson.id, dueDate: LessonReviewEngine.initialDueDate(completedAt: date))
        }
        for day in 1...20 where day % 7 != 5 {
            progress.activity.append(DailyActivity(date: ago(Double(day)).startOfDay, minutes: [42, 51, 38, 47, 45][day % 5], exercises: 9, points: 140))
        }
        let scores: [(AdvancedSkillDomain, Double)] = [(.reading, 0.86), (.listening, 0.66), (.writing, 0.71), (.speaking, 0.74), (.grammar, 0.63), (.vocabulary, 0.88)]
        for day in 1...12 {
            for (index, (skill, score)) in scores.enumerated() where (day + index) % 2 == 0 {
                progress.practiceSessions.append(PracticeSessionRecord(id: "guide-\(day)-\(index)", domain: skill, sourceID: "guide:\(skill.rawValue):\(day)",
                                                                       titleAr: skill.titleAr, level: .a2, score: min(0.98, score + Double(day % 3) * 0.03),
                                                                       minutes: 9, createdAt: ago(Double(day)), details: []))
            }
        }
        for (skill, correct) in [(LanguageSkill.reading, 43), (.listening, 33), (.grammar, 34), (.vocabulary, 46), (.practicalCommunication, 37)] {
            progress.skills[skill] = SkillProgress(skill: skill, attempts: 52, correct: correct, lastPracticedAt: ago(1))
        }
        await container.progressRepository.replace(with: progress)
        await container.progressRepository.savePlacementResult(PlacementResult(recommendedLevel: .a2, ability: -0.4, confidence: 0.85, responses: [], skills: [], completedAt: ago(24)))

        let words = lessons.prefix(6).flatMap(\.vocabulary).prefix(40).enumerated().map { index, word in
            ReviewCard(word: word, repetitions: 2, intervalDays: 3, dueDate: index < 9 ? ago(0) : now.addingTimeInterval(Double(index) * 86_400), lastReviewedAt: ago(4), addedAt: ago(14), confidence: 0.7, stabilityDays: 5)
        }
        let cards = words.enumerated().map { index, card -> ReviewCard in
            var card = card
            card.recalls = [Recall(at: ago(20), days: 7, right: index % 8 != 3), Recall(at: ago(4), days: 16, right: index % 6 != 1)]
            card.facets = [WordFacet.read.rawValue: FacetResult(right: 2), WordFacet.heard.rawValue: FacetResult(right: index % 3 == 0 ? 0 : 1), WordFacet.written.rawValue: FacetResult(right: index % 4 == 0 ? 1 : 0)]
            return card
        }
        await container.vocabularyRepository.replace(with: cards)
        let mistakes = [("He go to work by bus.", "He goes to work by bus.", ago(1)), ("She work in a bank.", "She works in a bank.", ago(3)), ("My father like coffee.", "My father likes coffee.", ago(6))]
        await container.learningMemoryRepository.replace(with: LearnerMemorySnapshot(mistakes: mistakes.enumerated().map { index, item in
            LearningMistake(id: "guide-\(index)", category: "grammar", source: "writing", prompt: item.1, learnerAnswer: item.0, correction: item.1,
                            explanationAr: LE("مع he وshe يأخذ الفعل في المضارع حرف s في آخره.", "With he and she, the present verb ends in s."), createdAt: item.2, reviewCount: 0, resolved: false)
        }))
        await container.session.importSnapshot(SessionSnapshot(hasCompletedOnboarding: true, displayName: english ? "Salem" : "سالم", selectedLevel: .a2,
                                                               points: 2_840, streak: 16, lastStudyDate: ago(1), streakFreezes: 2))
    }

    private static func say(_ ar: String, _ en: String) -> String { english ? en : ar }

    /// What a coach writes for a learner like this one.
    private static var guide: CoachGuide {
        CoachGuide(
            studiedAt: ISO8601DateFormatter().string(from: .now.addingTimeInterval(-10 * 3_600)), day: DayPlanStore.dayKey(.now.addingTimeInterval(-86_400)),
            message: say("قراءتك صارت قوية. ما ينقص جملك حرف واحد صغير: s بعد he وshe. نضبطه هذا الأسبوع، ونستعد لمقابلتك يوم الخميس.", "Your reading is strong now. What holds your sentences back is one small letter: the s after he and she. We'll fix it this week, and get ready for your interview on Thursday."),
            causes: [
                .init(id: "third-person-s", title: say("حرف s بعد he وshe", "The s after he and she"),
                      cause: say("العربية تغيّر أول الفعل لا آخره، فتنتبه لأوله وتنسى آخره.", "Arabic marks this at the start of the verb, so you look for it there and forget the end."),
                      evidence: ["He go to work by bus.", "She work in a bank."], skill: "grammar", status: "working",
                      how: say("قل الفاعل، ثم توقف لحظة قبل الفعل: he… goes.", "Say the subject first, then stop for a moment before the verb: he… goes.")),
                .init(id: "fast-speech", title: say("الكلمات الصغيرة في الكلام السريع", "Small words in fast speech"),
                      cause: say("تعرف الكلمات، لكن to وof وand تكاد لا تُسمع في الكلام الحقيقي.", "You know the words, but to, of and and are nearly silent in real speech."),
                      evidence: ["a cup of tea → a cuppa tea"], skill: "listening", status: "new",
                      how: say("اسمع مرة للمعنى، ثم مرة للكلمات الصغيرة وحدها.", "Listen once for the meaning, then once for the small words only."))
            ],
            weights: ["listening": 1.3, "grammar": 1.2], newWords: 1, picks: nil,
            sets: [.init(id: "guide-set", cause: "third-person-s", skill: "grammar", title: "He works, she works", titleAr: "هو يعمل وهي تعمل",
                         explain: say("مع he وshe وit أضف s إلى الفعل.", "With he, she and it, add s to the verb."), level: "A2",
                         tasks: [.init(kind: .tr, ask: "أخي يعمل في مستشفى.", given: "", answers: ["My brother works in a hospital."], why: "My brother = he."),
                                 .init(kind: .fix, ask: "صحّح الجملة.", given: "She live in Jeddah.", answers: ["She lives in Jeddah."], why: "she lives")], finished: nil)],
            texts: nil,
            said: [say("عندي مقابلة في مستشفى يوم الخميس.", "I have a hospital interview on Thursday.")]
        )
    }
}
#endif
