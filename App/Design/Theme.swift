import SwiftUI
import UIKit

/// Colour tokens (DESIGN.md, "Colour tokens"). Each has a light (Daylight) and a dark (Evening Kitchen) value in
/// Assets.xcassets; the page follows the time of day (`DayColours`). Colour never carries meaning alone: every warning
/// also has words and a symbol (DR-9).
enum Palette {
    static let background = Color("background")
    static let surface = Color("surface")
    static let ink = Color("ink")
    static let secondary = Color("secondary")
    static let edge = Color("edge")
    /// "Tap here" only (DR-20): filled buttons and the chosen day.
    static let action = Color("action")
    /// Text on an `action` button: white in light mode, dark in dark mode (D11).
    static let onAction = Color("onAction")
    /// Words to tap ("Swap", "Ate it"), and the pill behind them.
    static let link = Color("link")
    static let pill = Color("pill")
    /// An outlined button's fill and edge.
    static let ghost = Color("ghost")
    static let ghostEdge = Color("ghostEdge")
    /// The empty part of a ring or bar.
    static let track = Color("track")
    static let calories = Color("calories")
    static let protein = Color("protein")
    static let fibre = Color("fibre")
    /// Warning words, on their own plate where they stand on the page: red cannot be read on the morning light.
    static let warning = Color("warning")
    static let warningFill = Color("warningFill")
    static let cautionText = Color("cautionText")
    static let cautionFill = Color("cautionFill")
    static let glowMorning = Color("glowMorning")
    /// The page and boxes in the morning: blue in dark mode (owner, 11 December 2026), as always in light mode.
    static let pageMorning = Color("pageMorning")
    static let boxMorning = Color("boxMorning")
    /// Secondary text in the boxes, and on the page, where the yellow light is: lighter than `secondary` in dark mode.
    static let quietMorning = Color("quietMorning")
    static let skyQuietMorning = Color("skyQuietMorning")
    /// Secondary text on the page at midday and in the evening (DR-41): a little stronger than `secondary`, because
    /// the page has the worktop's grain and a box has none.
    static let skyQuiet = Color("skyQuiet")
    /// The morning's soft yellow light, and the rose it fades through.
    static let glowSun = Color("glowSun")
    static let glowRose = Color("glowRose")
    static let glowMidday = Color("glowMidday")
    static let glowEvening = Color("glowEvening")

    /// Every token by name, for the styles page (Design T2).
    static let all: [(name: String, color: Color)] = [
        ("background", background), ("surface", surface), ("ink", ink), ("secondary", secondary), ("edge", edge), ("action", action),
        ("onAction", onAction), ("link", link), ("pill", pill), ("ghost", ghost), ("ghostEdge", ghostEdge),
        ("track", track), ("calories", calories), ("protein", protein), ("fibre", fibre), ("warning", warning),
        ("warningFill", warningFill), ("cautionText", cautionText), ("cautionFill", cautionFill), ("glowSun", glowSun),
        ("glowRose", glowRose), ("glowMorning", glowMorning), ("pageMorning", pageMorning), ("boxMorning", boxMorning),
        ("quietMorning", quietMorning), ("skyQuietMorning", skyQuietMorning), ("skyQuiet", skyQuiet), ("glowMidday", glowMidday),
        ("glowEvening", glowEvening),
    ]
}

/// The text styles (DESIGN.md, "Type"; fonts DR-16). Sizes are at the default text size; every
/// style scales with Dynamic Type through its text style. Every number uses fixed-width digits.
enum TextRole: String, CaseIterable, Sendable {
    /// Page title ("Eat now", "Today", "Plan"): Bricolage Grotesque 34 pt bold (DR-31).
    case pageTitle
    /// The food's name on Eat's card: Bricolage Grotesque 30 pt bold (DR-31).
    case foodName
    /// Section title ("Eaten", "My recipes"): Bricolage Grotesque 20 pt bold.
    case sectionTitle
    /// Answer line on a sheet: Bricolage Grotesque 22 pt bold.
    case answer
    /// Row titles, buttons: SF Pro 17 pt semibold.
    case headline
    /// Body: SF Pro 17 pt regular.
    case body
    /// Row detail, chips: SF Pro 15 pt regular.
    case detail
    /// Small labels: SF Pro 13 pt regular.
    case small
    /// Ring centre number: SF Pro 22 pt bold.
    case ringNumber
}

extension View {
    /// Sets one of DESIGN.md's text styles.
    func textRole(_ role: TextRole) -> some View {
        modifier(TextRoleModifier(role: role))
    }
}

private struct TextRoleModifier: ViewModifier {
    @Environment(\.wordShade) private var wordShade
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.onStone) private var onStone
    let role: TextRole

    /// DR-42: words that stand on the bare page tell the page where, so no food lies under them.
    func body(content: Content) -> some View { styled(content).wordsOnStone(onStone) }

    @ViewBuilder private func styled(_ content: Content) -> some View {
        switch role {
        case .pageTitle:
            content.font(Font(Brand.font(size: 34, weight: 700, style: .largeTitle, dynamicTypeSize))).monospacedDigit()
        case .foodName:
            content.font(Font(Brand.font(size: 30, weight: 700, style: .largeTitle, dynamicTypeSize))).monospacedDigit()
        case .sectionTitle:
            content.font(Font(Brand.font(size: 20, weight: 700, style: .title3, dynamicTypeSize))).monospacedDigit()
                .shadow(color: wordShade.opacity(0.45), radius: 8)  // on the page, the morning light may be behind it
        case .answer:
            content.font(Font(Brand.font(size: 22, weight: 700, style: .title2, dynamicTypeSize))).monospacedDigit()
        case .headline:
            content.font(.headline).monospacedDigit()
        case .body:
            content.font(.body).monospacedDigit()
        case .detail:
            content.font(.subheadline).monospacedDigit()
        case .small:
            content.font(.footnote).monospacedDigit()
        case .ringNumber:
            content.font(.title2.bold()).monospacedDigit()
        }
    }
}

/// Bricolage Grotesque (DR-16), bundled as one variable font. Its named styles are unreliable, so
/// the weight is set on the font's own weight axis, and its optical size follows the point size.
enum Brand {
    static let family = "Bricolage Grotesque"

    private static let weightAxis = 0x7767_6874 as NSNumber      // 'wght'
    private static let opticalSizeAxis = 0x6F70_737A as NSNumber // 'opsz'
    private static let widthAxis = 0x7764_7468 as NSNumber       // 'wdth'

    static func font(size: CGFloat, weight: CGFloat, style: UIFont.TextStyle,
                     _ dynamicTypeSize: DynamicTypeSize) -> UIFont {
        let axes: [NSNumber: NSNumber] = [
            weightAxis: NSNumber(value: Double(weight)),
            opticalSizeAxis: NSNumber(value: Double(min(max(size, 12), 96))),
            widthAxis: 100,
        ]
        let descriptor = UIFontDescriptor(fontAttributes: [
            .family: family,
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): axes,
        ])
        let base = UIFont(descriptor: descriptor, size: size)
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize))
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base, compatibleWith: traits)
    }
}
