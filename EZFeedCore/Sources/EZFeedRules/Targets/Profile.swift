import Foundation

public enum Sex: String, Codable, Sendable, CaseIterable {
    case male, female
}

/// The typed activity level, used when there is not enough Apple Health data (CEO-13, E56). The factors are SACN's
/// adult physical activity levels (PAL): 25th centile, median and 75th centile (SACN, Dietary Reference Values for
/// Energy, 2011, paragraph S43).
public enum ActivityLevel: String, Codable, Sendable, CaseIterable {
    case lessActive, typical, moreActive

    public var factor: Double {
        switch self {
        case .lessActive: 1.49
        case .typical: 1.63
        case .moreActive: 1.78
        }
    }
}

/// N4: one goal at a time.
public enum Goal: String, Codable, Sendable, CaseIterable {
    case eatBetter, loseWeight, moreProtein, moreEnergy
}

/// What the targets are worked out from. Weight and height may come fresh from Apple Health; the app never saves
/// Health readings in the synced profile (CEO-6, N10), so this type is an input, not a stored record.
public struct Profile: Sendable, Equatable {
    public var ageYears: Int
    public var sex: Sex
    public var heightCm: Double
    public var weightKg: Double
    public var activity: ActivityLevel
    public var goal: Goal
    /// Asked only if female (Part 1).
    public var pregnant: Bool
    public var breastfeeding: Bool

    public init(ageYears: Int, sex: Sex, heightCm: Double, weightKg: Double, activity: ActivityLevel = .typical,
                goal: Goal = .eatBetter, pregnant: Bool = false, breastfeeding: Bool = false) {
        self.ageYears = ageYears
        self.sex = sex
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.activity = activity
        self.goal = goal
        self.pregnant = pregnant
        self.breastfeeding = breastfeeding
    }

    public var bmi: Double {
        let metres = heightCm / 100
        return weightKg / (metres * metres)
    }
}
