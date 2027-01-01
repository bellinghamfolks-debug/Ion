import Foundation

/// Time that was really spent. It stands still while the app is away from the screen, unless the app is still speaking there, so a phone in a
/// pocket is not an hour of study and a lesson done in five minutes is not fifteen.
enum StudyClock {
    private static let lock = NSLock()
    private static var away: TimeInterval = 0
    private static var leftAt: Date?
    /// When the learner was last in a menu, or last had a result counted. What is being finished now began after it.
    private static var began: Date?

    /// The time of day on a clock that stops with the learner. Only differences mean anything.
    static var now: Date { time(at: Date()) }

    private static func time(at date: Date) -> Date {
        lock.withLock { (leftAt.map { min($0, date) } ?? date).addingTimeInterval(-away) }
    }

    /// The app left the screen.
    static func leave(at date: Date = Date()) { lock.withLock { if leftAt == nil { leftAt = date } } }

    static func comeBack(at date: Date = Date()) {
        lock.withLock {
            if let leftAt { away += max(0, date.timeIntervalSince(leftAt)) }
            leftAt = nil
        }
    }

    /// Screens that only lead somewhere. Time spent choosing is not study.
    static let menus: Set<String> = ["Today", "DayBetween", "Practice", "PracticeGroup", "Path", "Me", "Library", "Articles", "GrammarCourse", "Careers", "Situations", "Missions", "SoundDrills",
                                     "Sounds", "ProduceSets", "WritingCourse", "MyReview", "MyProgress", "MyWords", "Search", "Settings", "Week", "Road", "Board"]

    static func begin(at date: Date = Date()) {
        let now = time(at: date)
        lock.withLock { began = now }
    }

    /// Minutes to write down for something that was just finished. `usual` is what it takes most people: it is the answer only when nothing was
    /// measured, and twice as much is the most that is believed.
    static func minutes(usual: Int, at date: Date = Date()) -> Int {
        let now = time(at: date), usual = max(1, usual)
        return lock.withLock {
            guard let start = began else { return usual }
            began = now
            return min(usual * 2, max(1, Int((now.timeIntervalSince(start) / 60).rounded())))
        }
    }

    /// For tests: nothing measured yet.
    static func reset() { lock.withLock { away = 0; leftAt = nil; began = nil } }
}
