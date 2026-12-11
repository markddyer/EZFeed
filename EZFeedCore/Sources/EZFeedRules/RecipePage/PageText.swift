import Foundation

/// N11, E31, E61: the page text the recipe check reads. The phone never sends a whole page: only the visible main
/// text, with scripts, styles, menus, headers, footers, forms, comments, account areas and adverts removed, and no
/// email address.
public enum PageText {
    /// N11: the most characters sent (about 6,000 tokens), the `Recipe` data included.
    public static let cap = 24_000

    /// Elements dropped with everything inside them (E61: headers, account areas and forms).
    static let droppedElements: Set<String> = [
        "header", "footer", "nav", "aside", "form", "button", "select", "dialog", "svg", "iframe", "canvas", "video",
        "audio", "picture", "head",
    ]

    /// Elements dropped when a word of their class or ID says what they are (E61: account areas, comments, menus).
    static let droppedWords: Set<String> = [
        "account", "login", "signin", "signup", "register", "profile", "user", "newsletter", "subscribe", "cookie",
        "cookies", "consent", "gdpr", "comment", "comments", "share", "social", "popup", "modal", "menu", "breadcrumb",
        "breadcrumbs", "nav", "navigation", "sidebar", "footer",
    ]

    /// Adverts are dropped too, but not one that holds the page's heading or its ingredients: Nigella's site puts the
    /// whole recipe inside "fixed-ad-container".
    static let advertWords: Set<String> = ["advert", "advertisement", "ad", "ads", "promo"]

    static let blockElements: Set<String> = [
        "p", "div", "li", "ul", "ol", "h1", "h2", "h3", "h4", "h5", "h6", "br", "tr", "table", "section", "article",
        "main", "dd", "dt", "dl", "blockquote", "figcaption", "hr", "pre",
    ]

    /// The page's visible main text, one line per block. Inside `<main>` when the page has one with real text,
    /// otherwise `<article>`, otherwise the whole body.
    public static func mainText(html: String) -> String {
        let tokens = HTML.tokens(html)
        for region in ["main", "article"] {
            let text = text(of: tokens, inside: region)
            if text.count >= 500 { return text }
        }
        return text(of: tokens, inside: nil)
    }

    private static func text(of tokens: [HTML.Token], inside region: String?) -> String {
        var out = ""
        var regionDepth = region == nil ? 1 : 0
        var skipping: (name: String, depth: Int)?
        for (index, token) in tokens.enumerated() {
            switch token {
            case .open(let name, let attributes, let selfClosing):
                if name == region { regionDepth += 1 }
                guard regionDepth > 0 else { continue }
                if var skip = skipping {
                    if name == skip.name, !selfClosing, !HTML.voidElements.contains(name) { skip.depth += 1 }
                    skipping = skip
                    continue
                }
                if !selfClosing, !HTML.voidElements.contains(name),
                   drops(name, attributes) || (isAdvert(attributes) && !holdsRecipe(tokens, from: index, name)) {
                    skipping = (name, 1)
                    continue
                }
                if blockElements.contains(name) { out.append("\n") }
                if name == "td" || name == "th" { out.append(" ") }
            case .close(let name):
                if let skip = skipping {
                    if name == skip.name { skipping = skip.depth > 1 ? (skip.name, skip.depth - 1) : nil }
                    continue
                }
                if name == region { regionDepth = max(0, regionDepth - 1) }
                if regionDepth > 0, blockElements.contains(name) { out.append("\n") }
            case .text(let text):
                guard regionDepth > 0, skipping == nil else { continue }
                out.append(HTML.collapse(HTML.decode(text.replacingOccurrences(of: "\n", with: " "))))
                out.append(" ")
            case .raw:
                continue
            }
        }
        let lines = out.split(separator: "\n").map { HTML.collapse(String($0)) }.filter { !$0.isEmpty }
        return maskEmails(lines.joined(separator: "\n"))
    }

    private static func drops(_ name: String, _ attributes: String) -> Bool {
        if droppedElements.contains(name) { return true }
        if HTML.attribute("aria-hidden", in: attributes) == "true" || HTML.attribute("hidden", in: attributes) != nil {
            return true
        }
        return words(attributes).contains(where: droppedWords.contains)
    }

    private static func isAdvert(_ attributes: String) -> Bool {
        words(attributes).contains(where: advertWords.contains)
    }

    /// The words of an element's class, ID and role.
    private static func words(_ attributes: String) -> [String] {
        let marks = [HTML.attribute("class", in: attributes), HTML.attribute("id", in: attributes),
                     HTML.attribute("role", in: attributes)].compactMap { $0 }.joined(separator: " ").lowercased()
        return marks.split { !$0.isLetter }.map(String.init)
    }

    /// Whether the element opened at `start` holds the page's main heading or a marked ingredient.
    private static func holdsRecipe(_ tokens: [HTML.Token], from start: Int, _ element: String) -> Bool {
        var depth = 0
        for token in tokens[start...] {
            switch token {
            case .open(let name, let attributes, let selfClosing):
                if name == "h1" || HTML.attribute("itemprop", in: attributes) == "recipeIngredient" { return true }
                if name == element, !selfClosing { depth += 1 }
            case .close(element):
                depth -= 1
                if depth == 0 { return false }
            default:
                continue
            }
        }
        return false
    }

    /// E61: no email address leaves the phone, even one inside the main content.
    static func maskEmails(_ text: String) -> String {
        guard text.contains("@"),
              let pattern = try? NSRegularExpression(pattern: "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}")
        else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return pattern.stringByReplacingMatches(in: text, range: range, withTemplate: "[email]")
    }

    /// N11, E31: the text sent, within the cap with the `Recipe` data counted in. The `Recipe` data goes whole; then
    /// the text from the first "Ingredients" or "Method" heading onward; then the text before it, nearest first.
    /// `cutShort` tells the check that the text was cut ("Page text cut short"), so a line it cannot see is not
    /// reported as missing.
    public static func cut(text: String, recipeDataCount: Int, cap: Int = PageText.cap) -> (text: String, cutShort: Bool) {
        let room = max(0, cap - recipeDataCount)
        guard text.count > room else { return (text, false) }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let headingAt = lines.firstIndex { line in
            let folded = line.lowercased().trimmingCharacters(in: .whitespaces)
            return folded.count <= 30 && (folded.hasPrefix("ingredients") || folded.hasPrefix("method"))
        } ?? 0
        let recipePart = lines[headingAt...].joined(separator: "\n")
        if recipePart.count >= room { return (String(recipePart.prefix(room)), true) }
        let before = lines[..<headingAt].joined(separator: "\n")
        let spare = room - recipePart.count - 1
        let kept = spare > 0 ? String(before.suffix(spare)) : ""
        return ((kept.isEmpty ? "" : kept + "\n") + recipePart, true)
    }
}
