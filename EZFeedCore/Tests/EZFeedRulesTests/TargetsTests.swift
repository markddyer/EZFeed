import Foundation
import Testing
@testable import EZFeedRules

@Suite struct TargetsTests {
    static let man = Profile(ageYears: 45, sex: .male, heightCm: 180, weightKg: 80)
    static let woman = Profile(ageYears: 35, sex: .female, heightCm: 165, weightKg: 70)

    func need(_ kcal: Double) -> EnergyNeed { EnergyNeed(kcal: kcal, source: .typedLevel) }

    func targets(_ profile: Profile, need kcal: Double) throws -> DayTargets {
        guard case .targets(let targets) = Targets.make(profile, need: need(kcal)) else {
            Issue.record("expected targets")
            throw CancellationError()
        }
        return targets
    }

    // MARK: CEO-3, adults only

    @Test func ceo3_age17GetsTotalsOnly() {
        var profile = Self.man
        profile.ageYears = 17
        #expect(Targets.make(profile, need: need(2500)) == .totalsOnly(.underEighteen))
    }

    @Test func ceo3_age18GetsFullTargetsFromThe15To18Column() throws {
        var profile = Self.man
        profile.ageYears = 18
        let day = try targets(profile, need: 2500)
        #expect(day.references[.calciumMg] == 1000)
        #expect(day.references[.ironMg] == 11.3)
        #expect(day.fibreG == 30)
    }

    @Test func part1_pregnantOrBreastfeedingGetsTotalsOnly() {
        var profile = Self.woman
        profile.pregnant = true
        #expect(Targets.make(profile, need: need(2000)) == .totalsOnly(.pregnant))
        profile.pregnant = false
        profile.breastfeeding = true
        #expect(Targets.make(profile, need: need(2000)) == .totalsOnly(.breastfeeding))
    }

    // MARK: N5 weight-loss target and day range (CEO-10, CEO-12)

    @Test func n5_womanNeed2000Gets1400To1550() throws {
        var profile = Self.woman
        profile.goal = .loseWeight
        let day = try targets(profile, need: 2000)
        #expect(day.goal == .loseWeight)
        #expect(day.energyKcal == 1400)
        #expect(day.energyAimKcal == 1400...1550)
        #expect(day.energyMaxKcal == 1550)
    }

    @Test func n5_manNeed2600GetsTarget2000Range1900To2150() throws {
        var profile = Self.man
        profile.goal = .loseWeight
        let day = try targets(profile, need: 2600)
        #expect(day.energyKcal == 2000)
        #expect(day.energyAimKcal == 1900...2150)
    }

    @Test func n5_targetNeverAboveNeedMinus150() throws {
        var profile = Self.woman
        profile.goal = .loseWeight
        let day = try targets(profile, need: 1600)  // need - 600 = 1000, floor 1400, need - 150 = 1450
        #expect(day.energyKcal == 1400)
        #expect(day.energyMaxKcal == 1450)
    }

    @Test func n5_need1450WithFloor1400IsRefused() throws {
        var profile = Self.woman
        profile.goal = .loseWeight
        #expect(Targets.weightLossBlock(profile, needKcal: 1450) == .needTooLow)
        let day = try targets(profile, need: 1450)
        #expect(day.goal == .eatBetter)
        #expect(day.switchedToEatBetter == .needTooLow)
        #expect(day.energyKcal == 1450)
    }

    @Test func n5_bmiUnder18_5IsRefusedAndHealthyBMIIsWarned() throws {
        var profile = Self.woman
        profile.goal = .loseWeight
        profile.weightKg = 50  // BMI 18.4
        #expect(Targets.weightLossBlock(profile, needKcal: 2000) == .bmiUnder18_5)
        profile.weightKg = 60  // BMI 22.0
        let day = try targets(profile, need: 2000)
        #expect(day.goal == .loseWeight)
        #expect(day.bmiAlreadyHealthy)
        profile.weightKg = 80  // BMI 29.4
        #expect(try targets(profile, need: 2000).bmiAlreadyHealthy == false)
    }

    // MARK: Other goals (N4, E34, E36)

    @Test func n4_eatBetterAimsAt95To105AndNeverAbove110() throws {
        let day = try targets(Self.man, need: 2500)
        #expect(day.energyKcal == 2500)
        #expect(day.energyAimKcal == 2375...2625)
        #expect(abs(day.energyMaxKcal - 2750) < 0.001)
    }

    @Test func e36_proteinIs075PerKgOr12InMoreProteinAndCappedAt16() throws {
        #expect(try targets(Self.man, need: 2500).proteinG == 60)
        var profile = Self.man
        profile.goal = .moreProtein
        let day = try targets(profile, need: 2500)
        #expect(abs(day.proteinG - 96) < 0.001)
        #expect(abs(day.proteinCapG - 128) < 0.001)
    }

    @Test func r3_13_saturatedFatIsTenPercentOfTheEnergyTarget() throws {
        let day = try targets(Self.man, need: 2500)
        #expect(abs(day.limits.saturatesG - 27.78) < 0.01)
        var profile = Self.woman
        profile.goal = .loseWeight
        // 10% of a 1,400 kcal target: 140 kcal / 9 = about 15.6 g.
        #expect(abs(try targets(profile, need: 2000).limits.saturatesG - 15.56) < 0.01)
    }

    @Test func n3_fixedLimits() throws {
        let limits = try targets(Self.man, need: 2500).limits
        #expect(limits.saltG == 6)
        #expect(limits.sugarsG == 90)
        #expect(limits.iodineUg == 940)
        #expect(limits.retinolDailyAverageUg == 1500)
        #expect(limits.oilyFishPerWeek == 4)
        #expect(try targets(Self.woman, need: 2000).limits.oilyFishPerWeek == 2)
    }

    // MARK: UK reference values (PHE 2016)

    @Test func ceo3_referenceValuesByAgeAndSex() {
        let woman45 = ReferenceValues.daily(ageYears: 45, sex: .female)
        #expect(woman45[.ironMg] == 14.8)
        #expect(woman45[.magnesiumMg] == 270)
        #expect(ReferenceValues.daily(ageYears: 50, sex: .female)[.ironMg] == 8.7)
        let man70 = ReferenceValues.daily(ageYears: 70, sex: .male)
        #expect(man70[.niacinMg] == 15.5)
        #expect(man70[.thiaminMg] == 0.9)
        let woman80 = ReferenceValues.daily(ageYears: 80, sex: .female)
        #expect(woman80[.thiaminMg] == 0.7)
        #expect(woman80[.niacinMg] == 12.1)
        for age in [18, 30, 70, 80] {
            for sex in Sex.allCases {
                let values = ReferenceValues.daily(ageYears: age, sex: sex)
                #expect(values.count == 18, "age \(age) \(sex)")
                #expect(values[.vitaminCMg] == 40)
                #expect(values[.vitaminDUg] == 10)
            }
        }
    }
}

@Suite struct EnergyNeedTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        return calendar
    }()
    static let now = ISO8601DateFormatter().date(from: "2026-12-08T10:00:00Z")!

    func daysAgo(_ count: Int) -> Date {
        Self.calendar.date(byAdding: .day, value: -count, to: Self.now)!
    }

    @Test func ceo13_henryRestingEnergy() {
        // Man, 45, 80 kg, 1.80 m: 0.0476 x 80 + 2.26 x 1.80 - 0.574 = 7.302 MJ = 1,745 kcal.
        let man = Profile(ageYears: 45, sex: .male, heightCm: 180, weightKg: 80)
        #expect(abs(EnergyNeedCalculator.restingKcal(man) - 7302 / 4.184) < 0.01)
        // Woman, 25, 60 kg, 1.65 m: 0.0433 x 60 + 2.57 x 1.65 - 1.180 = 5.6585 MJ.
        let woman = Profile(ageYears: 25, sex: .female, heightCm: 165, weightKg: 60)
        #expect(abs(EnergyNeedCalculator.restingKcal(woman) - 5658.5 / 4.184) < 0.01)
    }

    @Test func ceo13_noWatchDataUsesTheTypedLevel() {
        let man = Profile(ageYears: 45, sex: .male, heightCm: 180, weightKg: 80, activity: .moreActive)
        let need = EnergyNeedCalculator.need(man, healthDays: [], now: Self.now, calendar: Self.calendar)
        #expect(need.source == .typedLevel)
        #expect(need.kcal == (7302 / 4.184 * 1.78).rounded())
    }

    @Test func e56_sevenFullDaysUseHealth() {
        let man = Profile(ageYears: 45, sex: .male, heightCm: 180, weightKg: 80)
        let days = (1...7).map { HealthDay(day: daysAgo($0), restingKcal: 1800, activeKcal: 600, wornHours: 15) }
        let need = EnergyNeedCalculator.need(man, healthDays: days, now: Self.now, calendar: Self.calendar)
        #expect(need == EnergyNeed(kcal: 2400, source: .health(goodDays: 7, restingFromHealth: true)))
    }

    @Test func e56_sixGoodDaysUseTheTypedLevel() {
        let man = Profile(ageYears: 45, sex: .male, heightCm: 180, weightKg: 80)
        var days = (1...6).map { HealthDay(day: daysAgo($0), restingKcal: 1800, activeKcal: 600, wornHours: 15) }
        days.append(HealthDay(day: daysAgo(7), restingKcal: 1800, activeKcal: 200, wornHours: 3))  // 3-hour day
        days.append(HealthDay(day: daysAgo(0), restingKcal: 900, activeKcal: 100, wornHours: 5))  // today: unfinished
        days.append(HealthDay(day: daysAgo(15), restingKcal: 1800, activeKcal: 600, wornHours: 15))  // too old
        let need = EnergyNeedCalculator.need(man, healthDays: days, now: Self.now, calendar: Self.calendar)
        #expect(need.source == .typedLevel)
    }

    @Test func e6_outOfRangeReadingsAreIgnored() {
        let man = Profile(ageYears: 45, sex: .male, heightCm: 180, weightKg: 80)
        var days = (1...7).map { HealthDay(day: daysAgo($0), restingKcal: 9000, activeKcal: 500, wornHours: 15) }
        days.append(HealthDay(day: daysAgo(8), restingKcal: 1800, activeKcal: 5000, wornHours: 15))
        let need = EnergyNeedCalculator.need(man, healthDays: days, now: Self.now, calendar: Self.calendar)
        // Resting 9,000 is out of range on every day, so the formula stands in; the 5,000 active day is dropped.
        #expect(need.source == .health(goodDays: 7, restingFromHealth: false))
        #expect(need.kcal == (7302 / 4.184 + 500).rounded())
        #expect(!HealthRanges.weightKg.contains(700))
    }
}
