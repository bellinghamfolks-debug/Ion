import Foundation

/// How long a lesson really takes.
///
/// 1. A base estimate built from the lesson's actual content: each item's type,
///    the length of what is read or typed, the practice items the app adds,
///    and a short correction round.
/// 2. The learner's own pace, measured from the lessons they finish, so the
///    estimate becomes personal after a couple of lessons.
enum LessonDuration {
    private static let paceKey = "lessonDuration.paceRatios"
    private static let maxSamples = 12
    private static var cache: [String: Double] = [:]
    private static let lock = NSLock()

    // MARK: Base estimate

    static func seconds(for exercise: Exercise) -> Double {
        let readLength = Double(exercise.promptAr.count + (exercise.promptEn?.count ?? 0))
        let answerWords = Double(exercise.answer.split(separator: " ").count)
        switch exercise.type {
        case .explanation:
            // Listening to or reading the explanation and the model sentence.
            let text = Double(exercise.explanationAr.count)
            return min(100, 12 + text / 24)
        case .flashcard: return 11
        case .multipleChoice: return 8 + min(14, readLength / 35)
        case .listenAndChoose: return 10
        case .trueFalse: return 8
        case .matchPairs: return 32
        case .fillBlank: return 14 + min(10, readLength / 40)
        case .arrangeWords: return 8 + Double(exercise.tokens?.count ?? 4) * 2.4
        case .translation: return 14 + answerWords * 3.2
        case .listenType: return 16
        case .dictation: return 12 + answerWords * 3.2
        case .speak: return 18 + answerWords * 0.8
        }
    }

    /// Typical seconds for the lesson as the player runs it.
    static func baseSeconds(for lesson: Lesson) -> Double {
        // A content update can change a lesson and keep its name.
        let key = "\(ContentFiles.shared.revision) \(lesson.id)"
        lock.lock()
        if let cached = cache[key] { lock.unlock(); return cached }
        lock.unlock()
        var total: Double = lesson.exercises.reduce(0.0) { $0 + seconds(for: $1) }
        var graded = Double(lesson.exercises.filter { $0.type.isGraded }.count)
        // Practice items the player adds (matching, true/false, listen-and-type,
        // dictation, four spoken items, a sentence to understand and guided
        // translation) when the lesson has enough words; kept in step with
        // Scripts/lesson_duration.py.
        if lesson.vocabulary.count >= 3 {
            let translations = Double(guidedTranslations(forLessonID: lesson.id))
            let added: Double = 204  // 32 + 8 + 16 + 38 + 4 × 24 + 14
            total += added + translations * 20
            graded += 9 + translations
        }
        // A short correction round for the items a learner usually misses.
        total += graded * 0.12 * 12
        lock.lock()
        cache[key] = total
        lock.unlock()
        return total
    }

    /// Guided translation items the player adds, by level.
    static func guidedTranslations(forLessonID id: String) -> Int {
        switch id.prefix(2) {
        case "b2", "c1": return 2
        case "a2", "b1": return 1
        default: return 0  // A0 and A1 lessons already have four translation items of their own
        }
    }

    // MARK: Personal pace

    /// The learner's pace: real time divided by the base estimate (median of recent lessons).
    static var paceFactor: Double {
        let ratios = (UserDefaults.standard.array(forKey: paceKey) as? [Double]) ?? []
        guard ratios.count >= 2 else { return 1 }
        let sorted = ratios.sorted()
        let middle = sorted.count / 2
        let median = sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
        return min(2.5, max(0.3, median))
    }

    /// True once the estimate reflects the learner's own pace.
    static var isPersonal: Bool {
        ((UserDefaults.standard.array(forKey: paceKey) as? [Double]) ?? []).count >= 2
    }

    /// Minutes to show for a lesson, rounded sensibly.
    static func minutes(for lesson: Lesson) -> Int {
        let value = baseSeconds(for: lesson) * paceFactor / 60
        return max(2, Int(value.rounded()))
    }

    /// Records how long a finished lesson really took.
    static func record(lesson: Lesson, seconds: Double) {
        // Ignore lessons left open in the background or abandoned in seconds.
        guard seconds >= 45, seconds <= 3 * 3600 else { return }
        let ratio = seconds / max(60, baseSeconds(for: lesson))
        guard ratio > 0.1, ratio < 6 else { return }
        var ratios = (UserDefaults.standard.array(forKey: paceKey) as? [Double]) ?? []
        ratios.append(ratio)
        UserDefaults.standard.set(Array(ratios.suffix(maxSamples)), forKey: paceKey)
    }
}
