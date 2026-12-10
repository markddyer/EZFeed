import Foundation
import Testing
@testable import EZFeedRules

/// N2, E40: everyday UK words find the food table's foods.
@Suite struct EverydayWordsTests {
    let table: CoFIDTable

    init() throws { table = try CoFIDTable.bundled() }

    /// Every swap must find a food, so a new edition of the table cannot leave one pointing at nothing.
    @Test func n2_everyEverydayWordFindsAFood() {
        for word in EverydayWords.swaps.keys.sorted() {
            #expect(!table.everydaySearch(word).isEmpty, "\(word)")
        }
    }

    @Test func n2_everydayWordsFindTheTablesOwnFood() {
        let wanted = ["hummus": "Houmous", "greek yoghurt": "Yogurt, Greek", "gin": "Spirits", "prosecco": "Wine, white, sparkling",
                      "jacket potato": "Potatoes, old, baked, flesh and skin", "granola": "Breakfast cereal, crunchy",
                      "cashews": "Cashew", "satsumas": "Oranges", "marmite": "Yeast extract"]
        for (word, start) in wanted {
            let first = table.everydaySearch(word).first?.name ?? "none"
            #expect(first.hasPrefix(start), "\(word): \(first)")
        }
    }

    /// Plain words keep the search they had.
    @Test func n2_wordsTheTableKnowsAreUnchanged() {
        for word in ["apples", "bread", "cour", "cheddar", "milk"] {
            #expect(table.everydaySearch(word, limit: 10) == table.search(word, limit: 10))
        }
        #expect(table.everydaySearch("").isEmpty)
        #expect(table.everydaySearch("zorblatt").isEmpty)
    }
}
