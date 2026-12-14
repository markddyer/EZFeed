import EZFeedRules
import Foundation
import Testing
@testable import EZFeedAI

/// N17: BBC Good Food ideas, found by the phone. Every page here is made up.
struct SiteIdeasTests {
    static let list = URL(string: "https://www.bbcgoodfood.com/recipes/collection/one-pot-recipes")!

    static func recipe(_ name: String, prep: Int? = 10, ingredients: [String] = ["200 g made-up rice", "1 onion"],
                       method: String = "Cook it.") -> String {
        let lines = ingredients.map { "\"\($0)\"" }.joined(separator: ",")
        let time = prep.map { "\"prepTime\":\"PT\($0)M\"," } ?? ""
        return #"""
        <html><head><title>\#(name)</title><script type="application/ld+json">{"@type":"Recipe","name":"\#(name)",
        \#(time)"recipeYield":"4","recipeIngredient":[\#(lines)],"recipeInstructions":"\#(method)"}</script></head></html>
        """#
    }

    @Test func n17_onlyRecipePagesOfTheSiteCount() {
        let html = """
        <a href="/recipes/collection">All lists</a>
        <a href="https://www.bbcgoodfood.com/recipes/made-up-soup">Soup</a>
        <a href="/recipes/made-up-curry/">Curry</a>
        <a href="/recipes/made-up-soup?utm=1#top">Soup again</a>
        <a href="/recipes/collection/easy-recipes">A list</a>
        <a href="/recipes/category/dinner">A category</a>
        <a href="/howto/guide/made-up-guide">A guide</a>
        <a href="http://www.bbcgoodfood.com/recipes/made-up-http">http becomes https</a>
        <a href="https://evil.example.com/recipes/made-up-trap">Another site</a>
        <a href="https://www.bbcgoodfood.com.evil.co.uk/recipes/made-up-trap">A look-alike site</a>
        <a href="https://www.bbcgoodfood.com:8443/recipes/made-up-port">A port</a>
        <a href="https://user@www.bbcgoodfood.com/recipes/made-up-user">A user name</a>
        <a href="/recipes/Made-Up-CAPS">Capital letters</a>
        <a href="javascript:alert(1)">Not a link</a>
        """
        #expect(SiteIdeas.recipeLinks(inHTML: html, page: Self.list) == [
            "https://www.bbcgoodfood.com/recipes/made-up-soup",
            "https://www.bbcgoodfood.com/recipes/made-up-curry",
            "https://www.bbcgoodfood.com/recipes/made-up-http",
            "https://www.bbcgoodfood.com/recipes/made-up-user",
        ])
    }

    @Test func n17_fourUnseenPagesFromEachListAndTwelveInAll() {
        let a = (1...8).map { "a\($0)" }
        let b = ["a1", "b1", "b2", "b3", "b4", "b5"]
        let c = (1...8).map { "c\($0)" }
        let d = (1...8).map { "d\($0)" }
        #expect(SiteIdeas.toRead(lists: [a, b, c], seen: ["a2", "c1"])
            == ["a1", "a3", "a4", "a5", "b1", "b2", "b3", "b4", "c2", "c3", "c4", "c5"])
        #expect(SiteIdeas.toRead(lists: [a, b, c, d], seen: []).count == 12)
        #expect(SiteIdeas.toRead(lists: [[], ["x"]], seen: ["x"]).isEmpty)
    }

    @Test func n17_anIdeaNeedsANameAndTwoIngredientLines() throws {
        let link = "https://www.bbcgoodfood.com/recipes/made-up-soup"
        let idea = try #require(SiteIdeas.idea(link: link, html: Self.recipe("Made-up soup", prep: 15)))
        #expect(idea.link == link)
        #expect(idea.name == "Made-up soup")
        #expect(idea.reason == "15 min prep")
        #expect(idea.ingredients == ["200 g made-up rice", "1 onion"])
        #expect(SiteIdeas.idea(link: link, html: Self.recipe("Made-up chilli recipe"))?.name == "Made-up chilli")
        // An app-only recipe has no ingredient lines.
        #expect(SiteIdeas.idea(link: link, html: Self.recipe("Made-up soup", ingredients: [])) == nil)
        #expect(SiteIdeas.idea(link: link, html: Self.recipe("Made-up soup", ingredients: ["1 onion"])) == nil)
        #expect(SiteIdeas.idea(link: link, html: Self.recipe("", prep: 15)) == nil)
        #expect(SiteIdeas.idea(link: link, html: "<html><body>No recipe</body></html>") == nil)
    }

    @Test func n17_theReasonComesFromThePage() {
        #expect(SiteIdeas.reason(PageRecipe(name: "A", prepMinutes: 15, cookMinutes: 30)) == "15 min prep")
        #expect(SiteIdeas.reason(PageRecipe(name: "A", totalMinutes: 45)) == "45 min")
        #expect(SiteIdeas.reason(PageRecipe(name: "A", cookMinutes: 100)) == "1 h 40 min")
        #expect(SiteIdeas.reason(PageRecipe(name: "A")) == "")
    }

    @Test func n17_n18_theEasiestThreeAreKeptInTheSitesOrderWhenEqual() {
        func idea(_ name: String, prep: Int?, ingredients: Int) -> HuntIdea {
            var idea = HuntIdea(link: "https://www.bbcgoodfood.com/recipes/\(name)", name: name, reason: "")
            idea.page = PageRecipe(name: name, ingredients: (0..<ingredients).map { "food \($0)" }, prepMinutes: prep)
            return idea
        }
        let ideas = [idea("slow", prep: 30, ingredients: 6), idea("quick", prep: 6, ingredients: 6),
                     idea("many", prep: 6, ingredients: 16), idea("quick-too", prep: 6, ingredients: 6),
                     idea("no-time", prep: nil, ingredients: 4)]
        #expect(SiteIdeas.easiest(ideas).map(\.name) == ["quick", "quick-too", "many"])
        // A "to serve" line is not counted (N18).
        let served = PageRecipe(name: "A", ingredients: (0..<6).map { "food \($0)" } + ["crusty bread, to serve"],
                                prepMinutes: 6)
        #expect(SiteIdeas.score(served) == SiteIdeas.score(PageRecipe(name: "A", ingredients: (0..<6).map { "food \($0)" },
                                                                      prepMinutes: 6)))
    }

    @Test func n17_newThisWeekMixesTheSitesSoNoneFillsTheRow() {
        func ideas(_ site: String, _ count: Int) -> [HuntIdea] {
            (1...count).map { HuntIdea(link: "https://\(site)/\($0)", name: "\(site) \($0)", reason: "") }
        }
        let mixed = SiteIdeas.mixed(hunt: ideas("h", 7), site: ideas("s", 4))
        #expect(mixed.map(\.name) == ["h 1", "s 1", "h 2", "s 2", "h 3", "s 3", "h 4", "h 5"])
        #expect(SiteIdeas.mixed(hunt: [], site: ideas("s", 2)).map(\.name) == ["s 1", "s 2"])
        #expect(SiteIdeas.mixed(hunt: ideas("h", 2), site: []).map(\.name) == ["h 1", "h 2"])
        #expect(SiteIdeas.mixed(hunt: ideas("h", 1), site: ideas("h", 1)).count == 1)
    }

    @Test func n17_oneRecordForEachHuntWeek() {
        let week = Date(timeIntervalSince1970: 1_797_177_600)
        #expect(SiteIdeas.runID(week: week) == "site:www.bbcgoodfood.com:1797177600")
        #expect(SiteIdeas.runID(week: week).hasPrefix(SiteIdeas.runPrefix))
        #expect(SiteIdeas.lists.count == 3)
        #expect(SiteIdeas.lists.allSatisfy { $0.host == SiteIdeas.host && $0.path.hasPrefix("/recipes/collection/") })
    }
}
