import Foundation
import Testing
@testable import EZFeedDev

/// DX5: EZFeedDev's launch flags. Each test name starts with its rule ID (DX10).
struct SampleLaunchTests {
    @Test func dx5_noFlagsMeansTheRealApp() throws {
        let launch = try SampleLaunch.parse(["EZFeedDev"]).get()
        #expect(launch == nil)
    }

    @Test func dx5_openScreenAloneUsesTheMadeUpDay() throws {
        let launch = try #require(try SampleLaunch.parse(["EZFeedDev", "-openScreen", "today"]).get())
        #expect(launch.sample == .day)
        #expect(launch.screen == .today)
        #expect(launch.clock == nil)
        // The plan, the list and the recipes are in the made-up week only.
        for screen in ["plan", "shopping", "recipes", "recipe"] {
            #expect(try SampleLaunch.parse(["EZFeedDev", "-openScreen", screen]).get()?.sample == .week)
        }
    }

    @Test func dr31_everyScreenOpensInItsTab() {
        #expect(AppLaunch.real.screen.tab == .eat)
        #expect(AppScreen.me.tab == .today && AppScreen.aiUse.tab == .today)
        #expect(AppScreen.recipe.tab == .recipes)
    }

    @Test func dx5_allThreeFlags() throws {
        let args = ["EZFeedDev", "-sampleData", "empty", "-openScreen", "me", "-clock", "2026-12-08T08:30"]
        let launch = try #require(try SampleLaunch.parse(args).get())
        #expect(launch.sample == .empty)
        #expect(launch.screen == .me)
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: try #require(launch.clock))
        #expect(parts == DateComponents(year: 2026, month: 12, day: 8, hour: 8, minute: 30))
    }

    @Test func dx5_badValueGivesOneFixLine() {
        let result = SampleLaunch.parse(["EZFeedDev", "-sampleData", "month"])
        #expect(result == .failure(.init(line: "SAMPLE_FLAG_BAD: -sampleData month. fix: use day, week, empty, kitchen")))
    }

    @Test func dx5_missingValueGivesOneFixLine() {
        let result = SampleLaunch.parse(["EZFeedDev", "-clock"])
        #expect(result == .failure(.init(line: "SAMPLE_FLAG_BAD: -clock has no value. fix: add one, e.g. -clock 2026-12-08T08:30")))
    }

    @Test func dx5_otherSystemFlagsAreIgnored() throws {
        // Xcode and the simulator pass their own flags; they never turn sample mode on.
        let launch = try SampleLaunch.parse(["EZFeedDev", "-NSDoubleLocalizedStrings", "YES"]).get()
        #expect(launch == nil)
    }
}
