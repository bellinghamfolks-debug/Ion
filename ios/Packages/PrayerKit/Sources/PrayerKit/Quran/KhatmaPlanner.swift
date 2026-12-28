import Foundation

/// The day's share of a khatma. What was missed is spread over the days that are left, so one
/// bad day never turns into an impossible one, and reading ahead makes the coming days lighter.
public struct KhatmaPace: Sendable, Equatable {
    /// Days left, today included.
    public let daysLeft: Int
    /// Pages to read today, counted from where the day began.
    public let pagesToday: Int
    /// The last page of today's share.
    public let lastPageToday: Int
    /// What is still to be read of today's share.
    public let leftToday: Int
    /// Pages a day from tomorrow on, if today's share is completed.
    public let pagesPerDayAfterToday: Int
    /// Pages behind (positive) or ahead of (negative) the even plan made on the first day.
    public let behind: Int
    /// The last day of the plan has passed and pages remain.
    public let isOverdue: Bool
    public let isComplete: Bool
}

public enum KhatmaPlanner {
    /// - Parameters:
    ///   - dayIndex: whole days since the plan began (0 on the first day).
    ///   - pageAtDayStart: the next page to read when today began.
    ///   - currentPage: the next page to read now (`totalPages + 1` when finished).
    public static func pace(startPage: Int, totalPages: Int, targetDays: Int, dayIndex: Int,
                            pageAtDayStart: Int, currentPage: Int) -> KhatmaPace {
        let target = max(1, targetDays)
        let day = max(0, dayIndex)
        let from = min(max(startPage, pageAtDayStart), max(startPage, currentPage))
        let remaining = max(0, totalPages - from + 1)
        let daysLeft = max(1, target - day)
        let today = ceilDiv(remaining, daysLeft)
        let last = min(totalPages, from + today - 1)
        let left = max(0, last + 1 - currentPage)
        let afterToday = max(0, totalPages - max(last, currentPage - 1))
        let pages = totalPages - startPage + 1
        // Pages an even plan would have finished before today.
        let even = min(pages, ceilDiv(pages * min(day, target), target))
        return KhatmaPace(daysLeft: daysLeft, pagesToday: today, lastPageToday: last, leftToday: left,
                          pagesPerDayAfterToday: daysLeft > 1 ? ceilDiv(afterToday, daysLeft - 1) : 0,
                          behind: even - (from - startPage),
                          isOverdue: day >= target && currentPage <= totalPages,
                          isComplete: currentPage > totalPages)
    }

    /// Splits pages over the prayers still ahead today, the larger shares first.
    public static func split(_ pages: Int, over parts: Int) -> [Int] {
        guard parts > 0, pages > 0 else { return [] }
        let base = pages / parts, extra = pages % parts
        return (0..<parts).map { base + ($0 < extra ? 1 : 0) }.filter { $0 > 0 }
    }

    static func ceilDiv(_ a: Int, _ b: Int) -> Int { a <= 0 ? 0 : (a + b - 1) / b }
}
