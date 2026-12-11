import Foundation
import Testing
@testable import EZFeedRules

/// N14: the shopping lines a fridge photo shows.
@Suite struct ShoppingMatchTests {
    func line(_ name: String, id: String? = nil) -> ShoppingItem {
        ShoppingItem(id: id ?? "text:" + name, name: name, grams: 100, line: nil, aisle: .fruitVeg)
    }

    @Test func n14_theSameFoodOrTheSameWordsMatch() {
        let lines = [line("Onions"), line("Red onion"), line("Chopped tomatoes"), line("Milk, semi-skimmed", id: "cofid:12-1"),
                     line("Olive oil"), line("Free range eggs"), line("Coconut milk")]
        let seen = ShoppingMatch.seen(lines, in: [
            .init(name: "onion", food: nil), .init(name: "tomatoes", food: nil), .init(name: "milk", food: .cofid("12-1")),
            .init(name: "eggs", food: .cofid("12-9")),
        ])
        #expect(seen.map(\.name) == ["Onions", "Milk, semi-skimmed", "Free range eggs"])
    }

    @Test func n14_nothingSeenTicksNothing() {
        #expect(ShoppingMatch.seen([line("Onions")], in: []).isEmpty)
        #expect(ShoppingMatch.seen([], in: [.init(name: "onions", food: nil)]).isEmpty)
        #expect(ShoppingMatch.seen([line("Onions")], in: [.init(name: "", food: nil)]).isEmpty)
    }
}

@Suite struct LogTotalTests {
    /// E2, N3: a value unknown for one item is unknown for the meal, never a low guess.
    @Test func e2_aMealsTotalKeepsUnknownUnknown() {
        let a = log(food("Toast", [.energyKcal: 250, .fibreG: 5]), 100, "2026-12-08T08:00")
        let b = log(food("Jam", [.energyKcal: 260]), 10, "2026-12-08T08:00")
        let total = LogWriter.total([a, b])
        #expect(total[.energyKcal] == 276)
        #expect(total[.fibreG] == nil)
        #expect(LogWriter.total([]) == Nutrients())
    }
}
