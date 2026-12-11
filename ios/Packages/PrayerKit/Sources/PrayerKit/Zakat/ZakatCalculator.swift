import Foundation

/// Zakat on wealth (cash, gold, silver, trade goods) at 2.5% once the nisab is
/// reached and a lunar year has passed.
///
/// This covers the common cases. Agricultural produce, livestock, business
/// partnerships and disputed debts have their own rules; the app tells users to
/// consult a qualified scholar for those.
public struct ZakatInput: Codable, Sendable, Equatable {
    public var cash: Decimal = 0
    public var bankBalances: Decimal = 0
    /// Gold in grams of pure (24 karat) gold equivalent.
    public var goldGrams: Decimal = 0
    public var silverGrams: Decimal = 0
    public var tradeGoodsValue: Decimal = 0
    /// Money owed to the user that they expect to receive.
    public var receivables: Decimal = 0
    /// Debts the user must pay now (deducted).
    public var debtsDueNow: Decimal = 0
    public var goldPricePerGram: Decimal = 0
    public var silverPricePerGram: Decimal = 0
    public var nisabBasis: NisabBasis = .silver
    /// The user confirms a full lunar year (hawl) has passed on this wealth.
    public var hawlCompleted: Bool = true

    public init() {}
}

public enum NisabBasis: String, Codable, Sendable, CaseIterable, Identifiable {
    /// 85 grams of gold.
    case gold
    /// 595 grams of silver (lower threshold, more cautious for the poor).
    case silver
    public var id: String { rawValue }
}

public struct ZakatResult: Codable, Sendable, Equatable {
    public let totalZakatable: Decimal
    public let nisabValue: Decimal
    public let reachesNisab: Bool
    public let zakatDue: Decimal
}

public enum ZakatCalculator {
    public static let goldNisabGrams: Decimal = 85
    public static let silverNisabGrams: Decimal = 595
    public static let rate: Decimal = 0.025

    public static func calculate(_ input: ZakatInput) -> ZakatResult {
        let goldValue = input.goldGrams * input.goldPricePerGram
        let silverValue = input.silverGrams * input.silverPricePerGram
        var total = input.cash + input.bankBalances + goldValue + silverValue + input.tradeGoodsValue + input.receivables
        total -= input.debtsDueNow
        if total < 0 { total = 0 }

        let nisab: Decimal
        switch input.nisabBasis {
        case .gold: nisab = goldNisabGrams * input.goldPricePerGram
        case .silver: nisab = silverNisabGrams * input.silverPricePerGram
        }
        let reaches = nisab > 0 && total >= nisab
        let due = (reaches && input.hawlCompleted) ? total * rate : 0
        return ZakatResult(totalZakatable: total, nisabValue: nisab, reachesNisab: reaches, zakatDue: due)
    }
}

/// Zakat al-Fitr: one sa' of staple food per person, paid before the Eid prayer.
public enum ZakatAlFitr {
    /// A sa' by weight varies with the food; about 3 kg of rice is a commonly cited
    /// estimate. Shown as guidance only; the app points users to their local authority.
    public static let approximateKilogramsPerPerson: Decimal = 3

    public static func totalKilograms(people: Int) -> Decimal {
        Decimal(max(0, people)) * approximateKilogramsPerPerson
    }
}
