import Foundation

/// One finished day of Apple Health energy data, read fresh and never saved (CEO-6, N10).
public struct HealthDay: Sendable, Equatable {
    /// Any moment inside the day (local time).
    public var day: Date
    public var restingKcal: Double?
    public var activeKcal: Double?
    /// Hours the watch was worn that day.
    public var wornHours: Double

    public init(day: Date, restingKcal: Double?, activeKcal: Double?, wornHours: Double) {
        self.day = day
        self.restingKcal = restingKcal
        self.activeKcal = activeKcal
        self.wornHours = wornHours
    }
}

/// E6: readings outside these ranges are ignored; the app uses the last good reading or asks.
public enum HealthRanges {
    public static let weightKg: ClosedRange<Double> = 30...250
    public static let heightCm: ClosedRange<Double> = 120...230
    public static let restingKcal: ClosedRange<Double> = 800...3500
    public static let activeKcal: ClosedRange<Double> = 0...3000
}

public struct EnergyNeed: Sendable, Equatable {
    public enum Source: Sendable, Equatable {
        /// Resting energy (from Health, or the formula when Health has none) plus the average active energy of
        /// `goodDays` full days.
        case health(goodDays: Int, restingFromHealth: Bool)
        /// The formula times the typed activity level.
        case typedLevel
    }

    public let kcal: Double
    public let source: Source
}

public enum EnergyNeedCalculator {
    /// Resting energy (basal metabolic rate) in kcal a day from the Henry (2005) equations with weight and height,
    /// the ones SACN chose (Dietary Reference Values for Energy, 2011, Appendix 4, Table 18). Age bands as in Henry:
    /// 18-30, 30-60 and over 60. 1 kcal = 4.184 kJ.
    public static func restingKcal(_ profile: Profile) -> Double {
        let weight = profile.weightKg
        let height = profile.heightCm / 100
        let megajoules: Double = switch (profile.sex, profile.ageYears) {
        case (.male, ..<30): 0.0600 * weight + 1.31 * height + 0.473
        case (.male, ..<60): 0.0476 * weight + 2.26 * height - 0.574
        case (.male, _): 0.0478 * weight + 2.26 * height - 1.070
        case (.female, ..<30): 0.0433 * weight + 2.57 * height - 1.180
        case (.female, ..<60): 0.0342 * weight + 2.10 * height - 0.0486
        case (.female, _): 0.0356 * weight + 1.76 * height + 0.0448
        }
        return megajoules * 1000 / 4.184
    }

    /// CEO-13 and E56: with at least 7 full days (watch worn 12 hours or more, readings in range) among the last 14
    /// finished days, the need is resting energy plus the average active energy of those days. Otherwise it is the
    /// formula times the typed activity level (SACN's method).
    public static func need(_ profile: Profile, healthDays: [HealthDay], now: Date, calendar: Calendar) -> EnergyNeed {
        let today = calendar.startOfDay(for: now)
        guard let windowStart = calendar.date(byAdding: .day, value: -14, to: today) else {
            return typed(profile)
        }
        var seen = Set<Date>()
        let good = healthDays.filter { day in
            let start = calendar.startOfDay(for: day.day)
            guard start >= windowStart, start < today, !seen.contains(start) else { return false }
            guard day.wornHours >= 12, let active = day.activeKcal, HealthRanges.activeKcal.contains(active) else {
                return false
            }
            seen.insert(start)
            return true
        }
        guard good.count >= 7 else { return typed(profile) }
        let active = good.compactMap(\.activeKcal).reduce(0, +) / Double(good.count)
        let resting = good.compactMap(\.restingKcal).filter { HealthRanges.restingKcal.contains($0) }
        let restingKcal = resting.isEmpty ? restingKcal(profile) : resting.reduce(0, +) / Double(resting.count)
        return EnergyNeed(
            kcal: (restingKcal + active).rounded(),
            source: .health(goodDays: good.count, restingFromHealth: !resting.isEmpty))
    }

    static func typed(_ profile: Profile) -> EnergyNeed {
        EnergyNeed(kcal: (restingKcal(profile) * profile.activity.factor).rounded(), source: .typedLevel)
    }
}
