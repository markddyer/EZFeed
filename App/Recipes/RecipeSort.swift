import Foundation

/// DR-35 (R11): the order of "My recipes". The phone keeps the choice.
enum RecipeSort: String, CaseIterable, Identifiable {
    case newest, laziest, quickest

    static let key = "recipeSort"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .newest: "Newest"
        case .laziest: "Laziest"
        case .quickest: "Quickest"
        }
    }

    /// `newestFirst` is the stored order. Laziest: the highest score first (N18); a recipe not checked yet has no
    /// score and comes last. Quickest: the fewest minutes from start to plate; a recipe with no times comes last.
    /// Equal recipes keep the newest first.
    func sorted(_ newestFirst: [RecipeRecord]) -> [RecipeRecord] {
        switch self {
        case .newest:
            return newestFirst
        case .laziest:
            let scored = newestFirst.map { ($0, $0.state == .checked ? $0.lazyScore : -1) }
            return Self.stable(scored) { $0 > $1 }
        case .quickest:
            let timed = newestFirst.map { ($0, $0.totalMinutes ?? .infinity) }
            return Self.stable(timed) { $0 < $1 }
        }
    }

    private static func stable(_ items: [(RecipeRecord, Double)], _ before: (Double, Double) -> Bool) -> [RecipeRecord] {
        items.enumerated().sorted { first, second in
            if first.element.1 != second.element.1 { return before(first.element.1, second.element.1) }
            return first.offset < second.offset
        }
        .map(\.element.0)
    }
}
