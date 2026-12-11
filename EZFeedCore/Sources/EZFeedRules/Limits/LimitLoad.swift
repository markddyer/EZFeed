import Foundation

/// What food adds to the limits (N3): one item, one day or one 7-day window. E8: an unknown salt, saturated fat,
/// sugars, retinol or energy value uses the cautious stand-in; unknown iodine and protein are not guessed (E9, E36).
struct LimitLoad: Sendable, Equatable {
    var energyKcal = 0.0
    var saltG = 0.0
    var saturatesG = 0.0
    var sugarsG = 0.0
    var retinolUg = 0.0
    var iodineUg = 0.0
    var proteinG = 0.0
    /// Portions, not grams.
    var liver = 0
    var oilyFish = 0

    init() {}

    init(_ entry: LogEntry, standIns: StandIns?) {
        func amount(_ nutrient: Nutrient) -> Double {
            entry.nutrients[nutrient]
                ?? standIns?.per100g(nutrient, group: entry.group).map { $0 * entry.grams / 100 }
                ?? 0
        }
        energyKcal = amount(.energyKcal)
        saltG = amount(.saltG)
        saturatesG = amount(.saturatesG)
        sugarsG = amount(.sugarsG)
        retinolUg = amount(.retinolUg)
        iodineUg = entry.nutrients[.iodineUg] ?? 0
        proteinG = entry.nutrients[.proteinG] ?? 0
        liver = entry.kind.contains(.liver) ? 1 : 0
        oilyFish = entry.kind.contains(.oilyFish) ? 1 : 0
    }

    static func + (a: LimitLoad, b: LimitLoad) -> LimitLoad {
        var sum = a
        sum += b
        return sum
    }

    static func += (a: inout LimitLoad, b: LimitLoad) {
        a.energyKcal += b.energyKcal
        a.saltG += b.saltG
        a.saturatesG += b.saturatesG
        a.sugarsG += b.sugarsG
        a.retinolUg += b.retinolUg
        a.iodineUg += b.iodineUg
        a.proteinG += b.proteinG
        a.liver += b.liver
        a.oilyFish += b.oilyFish
    }

    static func -= (a: inout LimitLoad, b: LimitLoad) {
        a.energyKcal -= b.energyKcal
        a.saltG -= b.saltG
        a.saturatesG -= b.saturatesG
        a.sugarsG -= b.sugarsG
        a.retinolUg -= b.retinolUg
        a.iodineUg -= b.iodineUg
        a.proteinG -= b.proteinG
        a.liver -= b.liver
        a.oilyFish -= b.oilyFish
    }

    /// The limits this food adds to. A limit already passed blocks only foods that add to it: once oily fish is over
    /// for the week, an apple still fits (N3).
    var adds: LimitSet {
        var kinds: LimitSet = []
        if energyKcal > 0 { kinds.insert(.energy) }
        if saltG > 0 { kinds.insert(.salt) }
        if saturatesG > 0 { kinds.insert(.saturates) }
        if sugarsG > 0 { kinds.insert(.sugars) }
        if retinolUg > 0 { kinds.insert(.vitaminA) }
        if iodineUg > 0 { kinds.insert(.iodine) }
        if liver > 0 { kinds.insert(.liver) }
        if oilyFish > 0 { kinds.insert(.oilyFish) }
        if proteinG > 0 { kinds.insert(.protein) }
        return kinds
    }
}

/// A set of limits, cheap enough for the Planner's search.
struct LimitSet: OptionSet, Sendable, Equatable {
    let rawValue: UInt16

    static let energy = LimitSet(rawValue: 1 << 0)
    static let salt = LimitSet(rawValue: 1 << 1)
    static let saturates = LimitSet(rawValue: 1 << 2)
    static let sugars = LimitSet(rawValue: 1 << 3)
    static let vitaminA = LimitSet(rawValue: 1 << 4)
    static let iodine = LimitSet(rawValue: 1 << 5)
    static let liver = LimitSet(rawValue: 1 << 6)
    static let oilyFish = LimitSet(rawValue: 1 << 7)
    static let protein = LimitSet(rawValue: 1 << 8)

    /// In E34's order (`LimitKind.allCases`).
    var kinds: [LimitKind] {
        LimitKind.allCases.enumerated().filter { contains(LimitSet(rawValue: 1 << UInt16($0.offset))) }.map(\.element)
    }
}
