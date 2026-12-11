import EZFeedRules
import Foundation
import Testing
@testable import EZFeedDev

/// DX12, DX-T5: EZFeedDev's log file.
struct DevLogTests {
    @Test func dx12_aLineHasThePrefixTheCodeAndNumbersOnly() {
        let line = DevLog.line(.cofidLoaded, [.ms: 45, .foods: 2887], now: Date(timeIntervalSince1970: 1_796_718_600))
        #expect(line == "EZFEEDDEV 2026-12-08T08:30:00Z COFID_LOADED ms=45 foods=2887")
    }

    @Test func dx12_filesOlderThanSevenDaysAreDeleted() throws {
        let folder = URL.temporaryDirectory.appending(path: "devlog-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let now = Date()
        let old = folder.appending(path: "ezfeed-dev-old.log")
        let recent = folder.appending(path: "ezfeed-dev-recent.log")
        for (file, days) in [(old, 8.0), (recent, 6.0)] {
            try Data("x\n".utf8).write(to: file)
            try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(-days * 86_400)],
                                                  ofItemAtPath: file.path)
        }
        DevLog.write(.storeOpened, [:], now: now, folder: folder)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(!names.contains("ezfeed-dev-old.log"))
        #expect(names.contains("ezfeed-dev-recent.log"))
        #expect(names.count == 2)
    }

    /// DX-T5: a planted food name and weight never reach the log.
    @Test @MainActor func dxT5_aLoggedFoodNameAndWeightNeverReachTheFile() async throws {
        let model = await sampleModel(.empty)
        let food = Food(id: .own(UUID()), name: "Plantedfoodname", per100g: Nutrients([.energyKcal: 100]))
        model.log(food, grams: 173, via: "check")
        let files = try FileManager.default.contentsOfDirectory(at: DevLog.folder, includingPropertiesForKeys: nil)
        let text = try files.map { try String(contentsOf: $0, encoding: .utf8) }.joined()
        // The weight is looked for only on the LOGGED lines: other lines hold times, and CI once loaded the food
        // table in 173 ms ("COFID_LOADED ms=173", 9 Dec 2026).
        let logged = text.split(separator: "\n").filter { $0.contains("LOGGED") }
        #expect(!logged.isEmpty)
        #expect(!text.contains("Plantedfoodname"))
        #expect(!logged.contains { $0.contains("173") })
    }
}

/// E6, CEO-6: Health readings.
struct HealthTests {
    @Test func e6_readingsOutOfRangeAreIgnoredAndTheNewestGoodOneWins() {
        let snapshot = HealthSnapshot.make(
            weights: [(80, at("2026-12-01T08:00")), (300, at("2026-12-07T08:00")), (79, at("2026-12-05T08:00"))],
            heightsCm: [(500, at("2026-12-06T08:00"))],
            days: [])
        #expect(snapshot.weightKg == 79)
        #expect(snapshot.weightAt == at("2026-12-05T08:00"))
        #expect(snapshot.heightCm == nil)
    }

    @Test func ceo6_weightIsAskedAfter7DaysWhenLosingWeightAnd14Otherwise() {
        let now = at("2026-12-08T08:00")
        let eightDays = at("2026-11-30T07:00")
        #expect(WeightCheck.needsWeight(lastReading: eightDays, goal: .loseWeight, now: now))
        #expect(!WeightCheck.needsWeight(lastReading: eightDays, goal: .eatBetter, now: now))
        #expect(WeightCheck.needsWeight(lastReading: nil, goal: .eatBetter, now: now))
    }
}

/// E27, ENG-T19: the expiry warning from day 80.
struct ExpiryLineTests {
    let built = at("2026-12-08T10:00")

    @Test func e27_day79SaysNothing() {
        #expect(ExpiryLine.line(buildDate: built, now: at("2027-02-25T12:00"), calendar: london) == nil)
    }

    @Test func e27_day80NamesTheDayItStopsOpening() {
        #expect(ExpiryLine.line(buildDate: built, now: at("2027-02-26T12:00"), calendar: london)
            == "Expires 8 March: update in TestFlight.")
    }

    @Test func e27_noBuildDateSaysNothing() {
        #expect(ExpiryLine.line(buildDate: nil, now: at("2027-02-26T12:00"), calendar: london) == nil)
    }
}

/// E57, ENG-T21: the early use check.
struct UseCheckTests {
    @Test func e57_theMedianSkipsUntimedLogs() {
        #expect(UseCheck.median([9, -1, 3, 5]) == 5)
        #expect(UseCheck.median([4, 8, -1, 2, 6]) == 5)
        #expect(UseCheck.median([-1]) == nil)
        #expect(UseCheck.line(6.6) == "Median log: 7 s")
    }

    @Test func e57_aOneTapLogCountsOnlyWithinTenMinutesOfOpening() {
        let opened = at("2026-12-08T08:00")
        #expect(UseCheck.oneTapSeconds(activeSince: opened, now: opened.addingTimeInterval(4)) == 4)
        #expect(UseCheck.oneTapSeconds(activeSince: opened, now: opened.addingTimeInterval(601)) == nil)
        #expect(UseCheck.oneTapSeconds(activeSince: nil, now: opened) == nil)
    }
}

/// DR-8, DR-21, Design T4: the Today layout follows the window and the fold, never the hinge angle. Sizes from
/// ~/.claude/reference/iphone-duo.md section 9.
struct DuoShapeTests {
    @Test func dr21_closedAndSideBySideAreOneColumn() {
        #expect(TodayView.shape(size: CGSize(width: 382, height: 678), fold: nil) == .closed)
        #expect(TodayView.shape(size: CGSize(width: 385, height: 669), fold: nil) == .closed)
        #expect(TodayView.shape(size: CGSize(width: 678, height: 466), fold: nil) == .closed)
    }

    @Test func dr8_openFlatAndBookAreTwoHalves() {
        #expect(TodayView.shape(size: CGSize(width: 951, height: 669), fold: nil) == .open)
        let book = CGRect(x: 455.5, y: 0, width: 40, height: 669)
        #expect(TodayView.shape(size: CGSize(width: 951, height: 669), fold: book) == .open)
    }

    @Test func dr21_laptopReadsAboveTheFoldAndTapsBelow() {
        let laptop = CGRect(x: 0, y: 373.5, width: 669, height: 40)
        #expect(TodayView.shape(size: CGSize(width: 669, height: 951), fold: laptop) == .laptop(laptop))
    }
}

/// DR-17, DR-19: the colours follow the time of day, on every screen.
struct DayColoursTests {
    private func colours(_ hour: Int, _ minute: Int = 0) throws -> DayColours {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/London"))
        let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: hour, minute: minute)))
        return .at(date, calendar: calendar)
    }

    @Test func dr19_morningIsBlueAndTheYellowLightGoesFirst() throws {
        let morning = try colours(8, 30)
        #expect(morning.page == Palette.pageMorning)
        #expect(morning.sun == 1 && morning.dawn == 1)
        // Dim yellow over charcoal is brown (owner, 11 December 2026): it is gone before the blue starts to go.
        let late = try colours(10, 30)
        #expect(late.sun == 0 && late.dawn == 1)
        for hour in [12, 20] {
            let later = try colours(hour)
            #expect(later.page == Palette.background)
            #expect(later.sun == 0 && later.dawn == 0)
        }
    }

    /// Owner, 11 December 2026: only Today had the new morning colours; the other screens named the old ones. So no
    /// screen names the page, box or quiet text colour itself.
    @Test func dr19_noScreenNamesItsOwnPageOrBoxColour() throws {
        let app = projectRoot.appending(path: "App")
        let files = try #require(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" && !["Design", "Dev"].contains($0.deletingLastPathComponent().lastPathComponent) }
        #expect(files.count > 40)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for old in ["Palette.background", "Palette.surface", "foregroundStyle(Palette.secondary"] {
                #expect(!text.contains(old), "\(file.lastPathComponent): \(old)")
            }
        }
    }
}

/// Design T16: what the approved mockups (panels 3 and 7) need from the words.
@MainActor
struct MockupWordsTests {
    @Test func dr1_lowTodayGivesTheNamesOnly() {
        #expect(Words.low([]) == nil)
        #expect(Words.low([.fibreG, .vitaminCMg]) == "fibre, vitamin C")
    }

    @Test func dr8_theWeekHasAShortName() {
        let today = FoodDay(year: 2026, month: 12, day: 13)
        #expect(Words.weekName(FoodDay(year: 2026, month: 12, day: 7), today: today) == "This week")
        #expect(Words.weekName(FoodDay(year: 2026, month: 12, day: 14), today: today) == "Next week")
    }

    @Test func dr7_theLoggedBarUsesTheShortName() async throws {
        let model = await sampleModel()
        let long = try #require(model.myFoods.first { $0.food.name.contains(",") }?.food)
        model.log(long, grams: 90, via: "card")
        #expect(model.banner?.text.contains(",") == false)
        #expect(model.banner?.text.hasSuffix(" 90 g") == true)
        // The log itself keeps the whole name.
        #expect(model.todayEntries.contains { $0.name == long.name && $0.grams == 90 })
    }
}
