import Foundation

/// A small HTML reader with no outside library (Foundation only, so it runs on Linux). It is not a full HTML parser:
/// it is enough to find a recipe page's `Recipe` data, its title and its main text (Part 6, N11, E61).
enum HTML {
    enum Token {
        case text(String)
        case open(name: String, attributes: String, selfClosing: Bool)
        case close(String)
        /// An element whose content is not HTML: script, style, title, textarea, noscript, template.
        case raw(name: String, attributes: String, content: String)
    }

    static let rawElements: Set<String> = ["script", "style", "title", "textarea", "noscript", "template"]
    static let voidElements: Set<String> = [
        "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr",
    ]

    // MARK: Tokens

    static func tokens(_ html: String) -> [Token] {
        let bytes = Array(html.utf8)
        var tokens: [Token] = []
        var index = 0
        var textStart = 0

        func string(_ from: Int, _ to: Int) -> String {
            from < to ? String(decoding: bytes[from..<to], as: UTF8.self) : ""
        }
        func flushText(upTo end: Int) {
            if textStart < end { tokens.append(.text(string(textStart, end))) }
        }
        func isNameByte(_ byte: UInt8) -> Bool {
            (byte >= 97 && byte <= 122) || (byte >= 65 && byte <= 90) || (byte >= 48 && byte <= 57) || byte == 45
                || byte == 58
        }
        /// The index of the `>` that ends a tag starting at `from`, skipping quoted attribute values.
        func tagEnd(_ from: Int) -> Int? {
            var at = from
            var quote: UInt8?
            while at < bytes.count {
                let byte = bytes[at]
                if let open = quote {
                    if byte == open { quote = nil }
                } else if byte == 34 || byte == 39 {
                    quote = byte
                } else if byte == 62 {
                    return at
                }
                at += 1
            }
            return nil
        }
        func find(_ needle: [UInt8], from: Int, caseless: Bool) -> Int? {
            guard !needle.isEmpty, from + needle.count <= bytes.count else { return nil }
            var at = from
            while at + needle.count <= bytes.count {
                var match = true
                for offset in 0..<needle.count {
                    var byte = bytes[at + offset]
                    if caseless, byte >= 65, byte <= 90 { byte += 32 }
                    if byte != needle[offset] { match = false; break }
                }
                if match { return at }
                at += 1
            }
            return nil
        }

        while index < bytes.count {
            guard bytes[index] == 60, index + 1 < bytes.count else { index += 1; continue }  // "<"
            let next = bytes[index + 1]
            // Comments and <!DOCTYPE ...>.
            if next == 33 {
                flushText(upTo: index)
                if index + 3 < bytes.count, bytes[index + 2] == 45, bytes[index + 3] == 45 {
                    let end = find(Array("-->".utf8), from: index + 4, caseless: false)
                    index = (end ?? bytes.count - 3) + 3
                } else {
                    index = (tagEnd(index) ?? bytes.count - 1) + 1
                }
                textStart = index
                continue
            }
            let closing = next == 47
            let nameStart = index + (closing ? 2 : 1)
            var nameEnd = nameStart
            while nameEnd < bytes.count, isNameByte(bytes[nameEnd]) { nameEnd += 1 }
            guard nameEnd > nameStart, let end = tagEnd(nameEnd) else { index += 1; continue }
            flushText(upTo: index)
            let name = string(nameStart, nameEnd).lowercased()
            if closing {
                tokens.append(.close(name))
                index = end + 1
                textStart = index
                continue
            }
            var attributes = string(nameEnd, end)
            let selfClosing = attributes.hasSuffix("/")
            if selfClosing { attributes.removeLast() }
            if rawElements.contains(name), !selfClosing {
                let closeTag = Array("</\(name)".utf8)
                let contentEnd = find(closeTag, from: end + 1, caseless: true) ?? bytes.count
                tokens.append(.raw(name: name, attributes: attributes, content: string(end + 1, contentEnd)))
                index = contentEnd < bytes.count ? (tagEnd(contentEnd) ?? bytes.count - 1) + 1 : bytes.count
            } else {
                tokens.append(.open(name: name, attributes: attributes, selfClosing: selfClosing))
                index = end + 1
            }
            textStart = index
        }
        flushText(upTo: bytes.count)
        return tokens
    }

    /// One attribute's value from a tag's attribute text: `attribute("content", in: #" property="og:title" content="x""#)`.
    static func attribute(_ name: String, in attributes: String) -> String? {
        // ASCII letters only, so both strings have the same characters at the same offsets.
        let lower = String(attributes.map { $0.isASCII ? Character($0.lowercased()) : $0 })
        var search = lower.startIndex
        while let found = lower.range(of: name, range: search..<lower.endIndex) {
            search = found.upperBound
            // A whole attribute name: preceded by a space and followed by "=".
            if found.lowerBound > lower.startIndex {
                let before = lower[lower.index(before: found.lowerBound)]
                guard before.isWhitespace else { continue }
            }
            var at = found.upperBound
            while at < lower.endIndex, lower[at].isWhitespace { at = lower.index(after: at) }
            guard at < lower.endIndex, lower[at] == "=" else { continue }
            at = lower.index(after: at)
            while at < lower.endIndex, lower[at].isWhitespace { at = lower.index(after: at) }
            guard at < lower.endIndex else { return "" }
            let offset = lower.distance(from: lower.startIndex, to: at)
            let start = attributes.index(attributes.startIndex, offsetBy: offset)
            let quote = attributes[start]
            if quote == "\"" || quote == "'" {
                let valueStart = attributes.index(after: start)
                let valueEnd = attributes[valueStart...].firstIndex(of: quote) ?? attributes.endIndex
                return decode(String(attributes[valueStart..<valueEnd]))
            }
            let valueEnd = attributes[start...].firstIndex(where: \.isWhitespace) ?? attributes.endIndex
            return decode(String(attributes[start..<valueEnd]))
        }
        return nil
    }

    // MARK: Text

    /// Decodes character references: the named ones UK recipe pages use and every numeric one.
    static func decode(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var out = ""
        out.reserveCapacity(text.count)
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if character == "&", let semicolon = text[index...].prefix(12).firstIndex(of: ";") {
                let name = String(text[text.index(after: index)..<semicolon])
                if let decoded = reference(name) {
                    out.append(decoded)
                    index = text.index(after: semicolon)
                    continue
                }
            }
            out.append(character)
            index = text.index(after: index)
        }
        return out
    }

    private static func reference(_ name: String) -> String? {
        func scalar(_ value: UInt32?) -> String? {
            guard let value, let scalar = Unicode.Scalar(value) else { return nil }
            return String(Character(scalar))
        }
        if name.hasPrefix("#x") || name.hasPrefix("#X") { return scalar(UInt32(name.dropFirst(2), radix: 16)) }
        if name.hasPrefix("#") { return scalar(UInt32(name.dropFirst())) }
        return named[name]
    }

    private static let named: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "frac12": "½", "frac14": "¼",
        "frac34": "¾", "frac13": "⅓", "frac23": "⅔", "frac18": "⅛", "deg": "°", "pound": "£", "eacute": "é",
        "egrave": "è", "ecirc": "ê", "aacute": "á", "agrave": "à", "acirc": "â", "iacute": "í", "icirc": "î",
        "iuml": "ï", "oacute": "ó", "ocirc": "ô", "ouml": "ö", "uacute": "ú", "uuml": "ü", "auml": "ä", "ccedil": "ç",
        "ntilde": "ñ", "ndash": "–", "mdash": "—", "rsquo": "’", "lsquo": "‘", "rdquo": "”", "ldquo": "“",
        "hellip": "…", "times": "×", "middot": "·", "bull": "•", "copy": "©", "reg": "®", "trade": "™",
        "shy": "", "thinsp": " ", "ensp": " ", "emsp": " ",
    ]

    /// Text from a string that may hold tags (some sites put <p> inside their `Recipe` data): tags become spaces,
    /// references are decoded, and runs of white space become one space.
    static func plain(_ text: String) -> String {
        var out = ""
        var inTag = false
        for character in text {
            if character == "<" { inTag = true; out.append(" "); continue }
            if character == ">", inTag { inTag = false; continue }
            if !inTag { out.append(character) }
        }
        return collapse(decode(decode(out)))
    }

    static func collapse(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
}
