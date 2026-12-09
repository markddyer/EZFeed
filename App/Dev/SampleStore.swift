import EZFeedAI
import EZFeedRules
import Foundation
import SwiftData

#if EZFEED_DEV
/// Made-up data for EZFeedDev's sample mode (DX5): a made-up adult, foods from the public CoFID table, and meals.
/// Nothing here is anyone's real data. The real EZFeed never fills a store (sample mode is EZFeedDev only).
enum SampleStore {
    /// CoFID search words for the made-up library, with a usual portion in grams.
    static let foods: [(search: String, grams: Double, liked: Bool)] = [
        ("yogurt greek", 150, true), ("oatcakes", 30, false), ("apples eating raw", 120, true),
        ("cheese cheddar", 30, true), ("tuna canned in brine", 100, false), ("bananas", 100, false),
        ("hummus", 50, false), ("carrots old raw", 80, false), ("bread wholemeal", 80, false),
        ("chicken breast grilled", 120, false), ("peanut butter smooth", 20, false), ("nuts mixed", 30, false),
    ]

    @MainActor
    static func fill(_ context: ModelContext, with sample: SampleData, table: CoFIDTable, now: Date,
                     calendar: Calendar) {
        let today = FoodDay(containing: now, calendar: calendar)
        let profile = ProfileRecord()
        profile.birthYear = 1986
        profile.birthMonth = 5
        profile.sex = Sex.male.rawValue
        profile.typedHeightCm = 178
        profile.typedWeightKg = 80
        profile.typedWeightAt = now
        profile.startedOn = today.adding(days: sample == .week ? -10 : 0, calendar: calendar).description
        profile.kitchenStepDone = sample != .kitchen
        context.insert(profile)
        guard sample != .empty, sample != .kitchen else { return }

        var library: [Food] = []
        for item in foods {
            guard var food = table.search(item.search).first?.asFood else { continue }
            food.portionGrams = item.grams
            let record = FoodRecord(food)
            record.liked = item.liked
            context.insert(record)
            library.append(food)
        }
        guard library.count >= 10 else { return }

        // Meals: (hour, minute, library index, grams); only those before `now` on today are logged.
        let meals: [(Int, Int, Int, Double)] = [
            (8, 0, 0, 150), (8, 5, 1, 30), (12, 45, 8, 80), (12, 50, 4, 100), (15, 30, 2, 120), (19, 0, 9, 120),
            (19, 5, 7, 80),
        ]
        let days = sample == .week ? (0...6).map { -$0 } : [0]
        for offset in days {
            let day = today.adding(days: offset, calendar: calendar)
            for meal in meals {
                guard let time = calendar.date(byAdding: DateComponents(hour: meal.0 - FoodDay.startHour,
                                                                        minute: meal.1),
                                               to: day.start(calendar: calendar)),
                      time <= now
                else { continue }
                // A missed lunch two days ago, so the week has a gap.
                if offset == -2, meal.0 == 12 { continue }
                let entry = LogWriter.entry(for: library[meal.2], grams: meal.3, eatenAt: time, calendar: calendar)
                context.insert(LogRecord(entry, via: "sample"))
            }
        }
        try? context.save()
    }

    /// Design T15's check (`-openScreen aiUse`): a made-up month of AI use, ending with a budget error, so the page
    /// shows the paused line at the top. Token counts are typical sizes from N11, not real use.
    @MainActor
    static func aiLog(now: Date, calendar: Calendar) -> [AIJobLogEntry] {
        let month = calendar.dateInterval(of: .month, for: now)?.start ?? now
        func day(_ number: Int, _ hour: Int) -> Date {
            calendar.date(byAdding: DateComponents(day: number - 1, hour: hour), to: month) ?? now
        }
        var log: [AIJobLogEntry] = []
        for number in 1...5 {
            log.append(AIJobLogEntry(job: .labelPhoto, model: AIModels.model(for: .careful).id, tokensIn: 2_400,
                                     tokensOut: 300, at: day(number, 9)))
            log.append(AIJobLogEntry(job: .packetMatch, model: AIModels.model(for: .quick).id, tokensIn: 800,
                                     tokensOut: 100, at: day(number, 9)))
            log.append(AIJobLogEntry(job: .typedMeal, model: AIModels.model(for: .quick).id, tokensIn: 1_500,
                                     tokensOut: 400, at: day(number, 13)))
        }
        let next = calendar.date(byAdding: .month, value: 1, to: month) ?? now
        log.append(AIJobLogEntry(job: .typedMeal, model: AIModels.model(for: .quick).id,
                                 failure: AIFailure(code: .budget, status: 400, pausedUntil: next), at: day(6, 13)))
        return log
    }
}
#endif
