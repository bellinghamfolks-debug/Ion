import Foundation

/// How well a passage was recited from memory.
public enum HifzGrade: Int, Codable, Sendable, CaseIterable {
    case forgot, hard, good, easy

    /// From a checked recitation.
    public init(accuracy: Double) {
        switch accuracy {
        case 0.995...: self = .good
        case 0.9..<0.995: self = .hard
        default: self = .forgot
        }
    }
}

/// When a memorised passage is due again. The gaps grow while it is recited well and close when
/// it slips, so weak places come back more often than firm ones.
public struct HifzSchedule: Codable, Sendable, Equatable {
    public var intervalDays: Int
    public var ease: Double
    public var repetitions: Int
    public var lapses: Int

    public init(intervalDays: Int = 0, ease: Double = 2.3, repetitions: Int = 0, lapses: Int = 0) {
        self.intervalDays = intervalDays; self.ease = ease; self.repetitions = repetitions; self.lapses = lapses
    }

    public static let maximumInterval = 60

    public func reviewed(_ grade: HifzGrade) -> HifzSchedule {
        var s = self
        switch grade {
        case .forgot:
            if repetitions > 0 { s.lapses += 1 }
            s.repetitions = 0
            s.ease = max(1.3, ease - 0.2)
            s.intervalDays = 0 // again today
        case .hard:
            s.repetitions += 1
            s.ease = max(1.3, ease - 0.1)
            s.intervalDays = max(1, Int((Double(intervalDays) * 1.2).rounded()))
        case .good, .easy:
            s.repetitions += 1
            if grade == .easy { s.ease = min(3, ease + 0.1) }
            let steps = [1, 3, 7]
            s.intervalDays = s.repetitions <= steps.count
                ? max(steps[s.repetitions - 1], intervalDays)
                : max(intervalDays + 1, Int((Double(intervalDays) * s.ease).rounded()))
            if grade == .easy, s.repetitions <= steps.count { s.intervalDays += 1 }
        }
        s.intervalDays = min(Self.maximumInterval, s.intervalDays)
        return s
    }

    /// 0…1, for showing how firm a passage is.
    public var strength: Double { min(1, Double(intervalDays) / 30) }
}
