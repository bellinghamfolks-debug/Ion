import Foundation

/// Counts the seven rounds of tawaf or the seven passes of sa'i.
public struct RitualCounter: Codable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable, CaseIterable { case tawaf, sai }

    public static let total = 7

    public let kind: Kind
    /// When each round was completed.
    public private(set) var laps: [Date]
    public let startedAt: Date

    public init(kind: Kind, startedAt: Date = Date(), laps: [Date] = []) {
        self.kind = kind; self.startedAt = startedAt; self.laps = Array(laps.prefix(Self.total))
    }

    public var completed: Int { laps.count }
    public var isFinished: Bool { completed >= Self.total }
    /// 1…7, the round being made now; 7 when finished.
    public var currentLap: Int { min(Self.total, completed + 1) }
    /// Sa'i goes from Safa to Marwa on odd passes and back on even ones, ending at Marwa.
    public var isTowardMarwa: Bool { currentLap % 2 == 1 }

    /// Counts a round. Two counts within `guardSeconds` are one: a double tap or an echo.
    @discardableResult
    public mutating func countLap(at date: Date = Date(), guardSeconds: TimeInterval = 8) -> Bool {
        guard !isFinished else { return false }
        if let last = laps.last, date.timeIntervalSince(last) < guardSeconds { return false }
        laps.append(date)
        return true
    }

    public mutating func undo() { _ = laps.popLast() }
}
