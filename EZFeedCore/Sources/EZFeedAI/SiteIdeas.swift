import EZFeedRules
import Foundation

/// N17 (R1, the owner's choice A, 14 December 2026): BBC Good Food ideas, found by the phone. Anthropic's search cannot
/// read the site (Open Question 7), so the weekly hunt never offers it. The phone reads the site's own lists of easy
/// meals: no AI, no cost, and nothing about the owner is sent (ordinary page downloads, N10 and E20).
public enum SiteIdeas {
    public static let host = "www.bbcgoodfood.com"
    /// The site's lists, read once in each hunt week.
    public static let lists = ["quick-and-easy-family-recipes", "one-pot-recipes", "quick-and-healthy-recipes"]
        .compactMap { URL(string: "https://\(host)/recipes/collection/\($0)") }
    /// Recipe pages read from one list, and from all of them.
    public static let perList = 4
    public static let pages = 12
    /// The ideas kept.
    public static let shown = 3
    /// A hunt record whose run ID starts with this holds the phone's own ideas (no new stored field, E26).
    public static let runPrefix = "site:"

    /// One record for each hunt week, so two phones keep one week once.
    public static func runID(week: Date) -> String {
        "\(runPrefix)\(host):\(Int(week.timeIntervalSince1970))"
    }

    /// The recipe pages a list page links to, in the page's order.
    public static func recipeLinks(inHTML html: String, page: URL) -> [String] {
        PageLinks.links(inHTML: html, page: page).filter(isRecipe).map(\.absoluteString)
    }

    /// Only `https://www.bbcgoodfood.com/recipes/<one name>`: never a list of recipes, and never another site.
    static func isRecipe(_ link: URL) -> Bool {
        let parts = link.path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard link.scheme == "https", link.host == host, link.port == nil, parts.count == 3, parts[0].isEmpty,
              parts[1] == "recipes" else { return false }
        let name = parts[2]
        return name.count > 2 && name != "collection" && name != "category"
            && name.allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber || $0 == "-") }
    }

    /// The pages to read: from each list its first `perList` links not seen before, in the list's order.
    public static func toRead(lists: [[String]], seen: Set<String>) -> [String] {
        var links: [String] = []
        for list in lists {
            var taken = 0
            for link in list where taken < perList && !seen.contains(link) && !links.contains(link) {
                links.append(link)
                taken += 1
            }
        }
        return Array(links.prefix(pages))
    }

    /// One idea from its recipe page. Nil without a name and 2 ingredient lines in the page's `Recipe` data (an
    /// app-only recipe has none).
    public static func idea(link: String, html: String) -> HuntIdea? {
        guard let read = HuntIdea(link: link, name: "", reason: "").reading(html: html), let page = read.page,
              page.ingredients.count >= 2, !page.isListPage else { return nil }
        // The site's data names some dishes "Chilli con carne recipe".
        var name = HuntCheck.line(page.name, limit: 80)
        if name.lowercased().hasSuffix(" recipe") { name = String(name.dropLast(7)) }
        guard !name.isEmpty else { return nil }
        var idea = read
        idea.name = name
        idea.reason = reason(page)
        return idea
    }

    /// N18 from what a page gives: its preparation minutes and its ingredient lines. The washing up is not known. A
    /// page with no preparation time counts all of its time; with no time at all, the most work.
    public static func score(_ page: PageRecipe) -> Double {
        let total = page.totalMinutes ?? ((page.prepMinutes ?? 0) + (page.cookMinutes ?? 0))
        let work = page.prepMinutes.flatMap { $0 > 0 ? $0 : nil } ?? (total > 0 ? total : 30)
        let counted = page.ingredients.filter { !IngredientLine.isToServe($0) }.count
        return LazyScore.score(handsOnMinutes: Double(work), washingUpItems: 0, ingredients: counted)
    }

    /// The easiest `shown`, the easiest first. Equal ones stay in the site's order.
    public static func easiest(_ ideas: [HuntIdea]) -> [HuntIdea] {
        let scored = ideas.enumerated().map { (at: $0.offset, idea: $0.element, score: $0.element.page.map(score) ?? 0) }
        return scored.sorted { $0.score != $1.score ? $0.score > $1.score : $0.at < $1.at }.prefix(shown).map(\.idea)
    }

    /// The card's reason, from the page: "15 min prep", else "45 min", else nothing (the card then names the site).
    public static func reason(_ page: PageRecipe) -> String {
        if let prep = page.prepMinutes, prep > 0 { return minutes(prep) + " prep" }
        let total = page.totalMinutes ?? (page.cookMinutes ?? 0)
        return total > 0 ? minutes(total) : ""
    }

    static func minutes(_ minutes: Int) -> String {
        guard minutes >= 90 else { return "\(minutes) min" }
        return "\(minutes / 60) h" + (minutes % 60 == 0 ? "" : " \(minutes % 60) min")
    }

    /// "New this week": one site after another, so no site fills the row. At most `Hunt.shown` from the hunt and
    /// `shown` from the phone's own reading.
    public static func mixed(hunt: [HuntIdea], site: [HuntIdea]) -> [HuntIdea] {
        let hunt = Array(hunt.prefix(Hunt.shown))
        let site = Array(site.prefix(shown))
        var mixed: [HuntIdea] = []
        for index in 0..<max(hunt.count, site.count) {
            for idea in [index < hunt.count ? hunt[index] : nil, index < site.count ? site[index] : nil] {
                if let idea, !mixed.contains(where: { $0.link == idea.link }) { mixed.append(idea) }
            }
        }
        return mixed
    }
}
