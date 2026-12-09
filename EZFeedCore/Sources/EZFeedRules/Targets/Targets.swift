import Foundation

/// Why the app shows totals only, with no targets, limits, Planner, "What do I eat now?" or goal modes. Logging
/// still works.
public enum TargetsOff: Sendable, Equatable {
    /// CEO-3: "Targets: adults only."
    case underEighteen
    /// Part 1: "Targets off while pregnant. Ask your midwife."
    case pregnant
    /// Part 1: "Targets off while breastfeeding. Ask your health visitor."
    case breastfeeding
}

/// N5: why "lose some weight" cannot be chosen ("Not available: BMI under 18.5."), or why it switched off.
public enum WeightLossBlock: Sendable, Equatable {
    case underEighteen, pregnant, breastfeeding, bmiUnder18_5, needTooLow
}

/// N3: daily and weekly upper limits for adults.
public struct Limits: Sendable, Equatable {
    /// UK government advice: no more than 6 g of salt a day.
    public let saltG: Double = 6
    /// SACN (2019): no more than 10% of the day's energy target (R3-13), at 9 kcal per gram.
    public let saturatesG: Double
    /// UK front-of-pack reference intake: 90 g of total sugars a day.
    public let sugarsG: Double = 90
    /// E9: 940 µg of iodine a day (EVM 2003, as quoted in SACN, Iodine and Health, 2014, paragraph 65).
    public let iodineUg: Double = 940
    /// NHS: no more than 1.5 mg of retinol a day on average over the week (E38 window).
    public let retinolDailyAverageUg: Double = 1500
    /// NHS: liver or liver pâté at most once a week.
    public let liverPerWeek: Int = 1
    /// NHS: up to 4 portions of oily fish a week; 2 for women who may have a child one day. The app cannot know
    /// that, so every female profile gets 2.
    public let oilyFishPerWeek: Int
    /// N16: NHS: at least 2 portions of fish a week, 1 of them oily. Shown on Week; not chased by the Planner.
    public let oilyFishAimPerWeek: Int = 1

    init(energyTargetKcal: Double, sex: Sex) {
        saturatesG = energyTargetKcal * 0.10 / 9
        oilyFishPerWeek = sex == .female ? 2 : 4
    }
}

public struct DayTargets: Sendable, Equatable {
    /// The goal in force. "Lose some weight" falls back to "eat better" when N5 refuses it.
    public let goal: Goal
    /// Set when "lose some weight" was chosen but N5 now refuses it: "Switched to Eat better: BMI under 18.5."
    public let switchedToEatBetter: WeightLossBlock?
    /// N5: "BMI already healthy." (shown once, then allowed).
    public let bmiAlreadyHealthy: Bool
    public let need: EnergyNeed
    public let energyKcal: Double
    /// The range the Planner aims for: N5's floor to the day ceiling in "lose some weight", otherwise 95% to 105%.
    public let energyAimKcal: ClosedRange<Double>
    /// Nothing may take the day above this: the N5 ceiling (hard), otherwise 110% of the target (E34).
    public let energyMaxKcal: Double
    public let proteinG: Double
    /// E36: never planned above 1.6 g per kg, in every goal.
    public let proteinCapG: Double
    public let fibreG: Double
    /// Vitamins and minerals, daily.
    public let references: [Nutrient: Double]
    public let limits: Limits
}

public enum TargetsResult: Sendable, Equatable {
    case targets(DayTargets)
    case totalsOnly(TargetsOff)
}

public enum Targets {
    /// N5: the NHS 12-week plan's figures. The plan never goes below these.
    public static func weightLossFloorKcal(_ sex: Sex) -> Double {
        sex == .male ? 1900 : 1400
    }

    /// N5: nil when "lose some weight" may be chosen. Checked again whenever weight or the profile changes.
    public static func weightLossBlock(_ profile: Profile, needKcal: Double) -> WeightLossBlock? {
        if profile.ageYears < 18 { return .underEighteen }
        if profile.pregnant { return .pregnant }
        if profile.breastfeeding { return .breastfeeding }
        if profile.bmi < 18.5 { return .bmiUnder18_5 }
        // CEO-10: no real cut fits when the need is less than 150 kcal above the floor.
        if needKcal < weightLossFloorKcal(profile.sex) + 150 { return .needTooLow }
        return nil
    }

    public static func make(_ profile: Profile, need: EnergyNeed) -> TargetsResult {
        // CEO-3: adults only.
        if profile.ageYears < 18 { return .totalsOnly(.underEighteen) }
        if profile.pregnant { return .totalsOnly(.pregnant) }
        if profile.breastfeeding { return .totalsOnly(.breastfeeding) }

        var goal = profile.goal
        var switched: WeightLossBlock?
        if goal == .loseWeight, let block = weightLossBlock(profile, needKcal: need.kcal) {
            goal = .eatBetter
            switched = block
        }

        let energy: Double
        let aim: ClosedRange<Double>
        let maximum: Double
        if goal == .loseWeight {
            // N5 (CEO-10, CEO-12): need - 600, never below the floor, never above need - 150. The day ceiling is
            // the target + 150, never above need - 150, and is hard.
            let floor = weightLossFloorKcal(profile.sex)
            let realCut = need.kcal - 150
            energy = min(max(need.kcal - 600, floor), realCut)
            maximum = min(energy + 150, realCut)
            aim = floor...maximum
        } else {
            energy = need.kcal
            aim = (energy * 0.95)...(energy * 1.05)
            maximum = energy * 1.10
        }

        // N4: UK reference 0.75 g/kg (DH 1991); "more protein" 1.2 g/kg; E36: never above 1.6 g/kg.
        let protein = profile.weightKg * (goal == .moreProtein ? 1.2 : 0.75)
        let healthyBMI = (18.5..<25).contains(profile.bmi)

        return .targets(DayTargets(
            goal: goal,
            switchedToEatBetter: switched,
            bmiAlreadyHealthy: goal == .loseWeight && healthyBMI,
            need: need,
            energyKcal: energy,
            energyAimKcal: aim,
            energyMaxKcal: maximum,
            proteinG: protein,
            proteinCapG: profile.weightKg * 1.6,
            fibreG: ReferenceValues.fibreG,
            references: ReferenceValues.daily(ageYears: profile.ageYears, sex: profile.sex),
            limits: Limits(energyTargetKcal: energy, sex: profile.sex)))
    }
}
