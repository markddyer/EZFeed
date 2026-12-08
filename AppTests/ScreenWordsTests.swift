import Foundation
import Testing
@testable import EZFeedDev

/// Design T17, DR-30: screen text stays short, never more than 8 words. Two checks: every line the rules can put on
/// screen (`Words`), and every literal string the screens pass to a text, button, label or title.
///
/// Build choice: the test reads the Swift sources, not `Localizable.xcstrings` (command-line builds do not fill the
/// catalogue), so it also catches new strings the moment they are written.
struct ScreenWordsTests {
    /// Longer lines the owner has allowed. Empty: none so far.
    static let allowed: Set<String> = []

    /// Words in a line: an interpolation counts as one word; separators (·, /, —) count as none.
    static func count(_ line: String) -> Int {
        let flat = line.replacing(/\\\([^)]*\)/, with: "X")
        return flat.split(whereSeparator: \.isWhitespace).filter { !["·", "/", "—", "-"].contains($0) }.count
    }

    @Test func dr30_countIgnoresSeparators() {
        #expect(Self.count("Logged: Apples 120 g · Undo") == 5)
        #expect(Self.count("\\(count) of \\(total) foods") == 4)
    }

    @Test func dr12_eatingTimesStopAtThreeOfThree() {
        #expect(Words.eatingTimes(0) == "0 of 3 eating times")
        #expect(Words.eatingTimes(2) == "2 of 3 eating times")
        #expect(Words.eatingTimes(4) == "3 of 3 eating times")
    }

    @Test func dr30_everyRuleLineIsEightWordsOrFewer() {
        for line in Words.allFixedLines where !Self.allowed.contains(line) {
            #expect(Self.count(line) <= 8, "DR-30: \(line)")
        }
    }

    @Test func dr30_everyScreenStringInTheCodeIsEightWordsOrFewer() throws {
        let app = projectRoot.appending(path: "App")
        let files = try #require(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" && !$0.path.contains("/Dev/") }
        let call = try Regex(#"(?:Text|Button|Label|Toggle|Picker|DatePicker|TextField|Link|navigationTitle|StateLine\(text:|WarningLine\(text:)\(\s*"((?:[^"\\]|\\.)*)""#)
        var found: [String] = []
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for match in source.matches(of: call) {
                if let text = match.output[1].substring { found.append(String(text)) }
            }
        }
        #expect(found.count > 40, "the scan found only \(found.count) strings")
        for line in found where !Self.allowed.contains(line) {
            #expect(Self.count(line) <= 8, "DR-30: \(line)")
        }
    }
}
