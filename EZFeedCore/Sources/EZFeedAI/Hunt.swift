import EZFeedRules
import Foundation

/// Part 9, N13, ENG-T18: the weekly recipe hunt. Anthropic's scheduled service runs it (`tools/hunt/hunt.py` sets it
/// up); the phone writes the message each run starts with, and checks what comes back.
public enum Hunt {
    /// OQ7: the UK recipe sites the hunt may search and read. Anthropic's service accepts each one (it refuses BBC Good
    /// Food), and on 11 December 2026 the app's own downloader and reader found the ingredients on each one's recipe
    /// pages. Out since then: Tesco (refuses the app at times) and Nigella (no `Recipe` data, so the phone cannot check
    /// its ingredients without AI).
    /// `tools/hunt/hunt.py` reads this list, so it is the only copy.
    public static let sites = [
        "beatthebudget.com",
        "diabetes.org.uk",
        "easypeasyfoodie.com",
        "kitchensanctuary.com",
        "pinchofnom.com",
        "slimmingeats.com",
        "thebatchlady.com",
        "waitrose.com",
        "www.nhs.uk",
    ]

    /// N13: it looks for 10, so about 5 are left after the links already seen.
    public static let candidates = 10
    /// DR-4: "New this week" shows about 5.
    public static let shown = 5
    /// The newest seen links sent with the message. The phone hides every seen link, also the older ones.
    public static let sentLinks = 200
    /// The main ingredients kept for each idea.
    public static let mainIngredients = 8
    /// The tool the hunt answers with; its input is `HuntAnswer`.
    public static let answerTool = "save_ideas"

    /// N10, N13: what a run is told: the owner's food rules and the links already seen. Never age, sex, weight, goal or
    /// log details: there is no way to pass them in.
    public static func message(likes: [String], never: [String], dislikes: [String], seen: [String]) -> String {
        func list(_ words: [String], limit: Int) -> String {
            let clean = words.map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(60) }
                .filter { !$0.isEmpty }
            return clean.isEmpty ? "nothing given" : clean.prefix(limit).joined(separator: ", ")
        }
        let links = seen.suffix(sentLinks)
        return """
        Find this week's \(candidates) recipe ideas.

        I like: \(list(likes, limit: 30))
        Never: \(list(never, limit: 100))
        Not keen on: \(list(dislikes, limit: 100))

        I have already seen these recipes. Do not offer them again:
        \(links.isEmpty ? "none yet" : links.joined(separator: "\n"))
        """
    }
}

/// What the hunt hands back: the input of its `save_ideas` tool.
public struct HuntAnswer: Codable, Sendable, Equatable {
    public struct Idea: Codable, Sendable, Equatable {
        public var link: String
        public var name: String
        /// DR-4: "15 min, one pan".
        public var reason: String
        /// The main ingredients: a traybake's name does not say what is in it (owner, 11 Dec 2026).
        public var main: [String]

        public init(link: String, name: String, reason: String, main: [String] = []) {
            self.link = link
            self.name = name
            self.reason = reason
            self.main = main
        }

        /// One idea with a missing part never spoils the others: `HuntCheck` drops it.
        public init(from decoder: any Decoder) throws {
            let parts = try decoder.container(keyedBy: CodingKeys.self)
            link = (try? parts.decode(String.self, forKey: .link)) ?? ""
            name = (try? parts.decode(String.self, forKey: .name)) ?? ""
            reason = (try? parts.decode(String.self, forKey: .reason)) ?? ""
            main = (try? parts.decode([String].self, forKey: .main)) ?? []
        }
    }

    public var ideas: [Idea]

    public init(ideas: [Idea]) {
        self.ideas = ideas
    }
}

/// One idea that passed the checks.
public struct HuntIdea: Codable, Sendable, Equatable, Identifiable {
    /// The page's public link, tidied; also its identity.
    public var link: String
    public var name: String
    public var reason: String
    /// Nil in ideas saved before 11 December 2026: this list is stored, so a new part must be optional.
    public var main: [String]?
    /// The recipe on its own page, read by the phone: for the owner's lists and the preview. Nil in older ideas.
    public var page: PageRecipe?
    public var id: String { link }
    public var ingredients: [String]? { page?.ingredients }
    public var servings: Double? { page?.servings }

    public init(link: String, name: String, reason: String, main: [String]? = nil) {
        self.link = link
        self.name = name
        self.reason = reason
        self.main = main
    }

    /// What the hunt says about it: the owner's lists are checked against this and the page's `ingredients`.
    public var texts: [String] { [name, reason] + (main ?? []) }

    /// Owner, 11 December 2026: the same idea with the ingredients on its page. Nil when the page has none that the
    /// phone can read: its foods are unknown (E5), and "Copy" could not read it either.
    public func reading(html: String) -> HuntIdea? {
        let recipes = RecipeData.recipes(inHTML: html)
        guard !recipes.isEmpty else { return nil }
        // Only what the lists and the preview use, each part cut to a sane length: it is stored with the idea.
        var recipe = recipes[RecipePick.pick(recipes, title: RecipeData.pageTitle(inHTML: html)).index]
        recipe.ingredients = recipe.ingredients.prefix(60).map { HuntCheck.line($0, limit: 160) }.filter { !$0.isEmpty }
        guard !recipe.ingredients.isEmpty else { return nil }
        recipe.name = HuntCheck.line(recipe.name, limit: 120)
        recipe.yieldText = ""
        recipe.method = recipe.method.prefix(40).map { String($0.prefix(1_500)) }
        recipe.imageLinks = Array(recipe.imageLinks.prefix(1))
        recipe.nutrition = recipe.nutrition.filter { $0.key == "calories" }.mapValues { String($0.prefix(40)) }
        var idea = self
        idea.page = recipe
        return idea
    }
}

public enum HuntCheck {
    /// The answer's ideas that may be shown. A page the hunt read could try to steer it, so a link counts only when it
    /// is https (E20), on one of the hunt's own sites, and points at a page (not the site's front page).
    public static func ideas(in answer: HuntAnswer) -> [HuntIdea] {
        var found: [HuntIdea] = []
        for idea in answer.ideas.prefix(Hunt.candidates * 2) {
            guard let link = SafeLink.tidy(idea.link), SafeLink.refusal(link) == nil, let host = link.host?.lowercased(), link.path.count > 1,
                  link.port == nil,
                  Hunt.sites.contains(where: { host == $0 || host.hasSuffix("." + $0) }),
                  !found.contains(where: { $0.link == link.absoluteString })
            else { continue }
            let name = line(idea.name, limit: 80)
            guard !name.isEmpty else { continue }
            let main = idea.main.prefix(Hunt.mainIngredients).map { line($0, limit: 40) }.filter { !$0.isEmpty }
            found.append(HuntIdea(link: link.absoluteString, name: name, reason: line(idea.reason, limit: 32), main: main))
        }
        return found
    }

    /// One plain line: no line breaks or control characters, cut at a whole word.
    static func line(_ text: String, limit: Int) -> String {
        let plain = String(String.UnicodeScalarView(text.unicodeScalars.map {
            CharacterSet.controlCharacters.contains($0) ? " " : $0
        }))
        let words = plain.split(whereSeparator: \.isWhitespace)
        var out = ""
        for word in words {
            let next = out.isEmpty ? String(word) : out + " " + word
            if next.count > limit { break }
            out = next
        }
        while let last = out.last, ",;:-–.".contains(last) { out.removeLast() }
        return out
    }
}
