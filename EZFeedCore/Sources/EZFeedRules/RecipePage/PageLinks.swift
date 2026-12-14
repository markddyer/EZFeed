import Foundation

/// N17: the links on a page, for a site's own list of recipes.
public enum PageLinks {
    /// Every `<a href>` on the page as a tidy public link (E16) that the app may download (E20), in the page's order,
    /// each one once. A link with no host is on the page's own site.
    public static func links(inHTML html: String, page: URL) -> [URL] {
        var found: [URL] = []
        var seen: Set<String> = []
        for case .open("a", let attributes, _) in HTML.tokens(html) {
            guard let href = HTML.attribute("href", in: attributes)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !href.isEmpty, let whole = URL(string: href, relativeTo: page)?.absoluteString,
                  let link = SafeLink.tidy(whole), SafeLink.refusal(link) == nil,
                  seen.insert(link.absoluteString).inserted
            else { continue }
            found.append(link)
        }
        return found
    }
}
