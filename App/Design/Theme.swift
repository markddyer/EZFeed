import SwiftUI
import UIKit

/// Colour tokens (DESIGN.md, "Colour tokens"). Each has a light (Daylight) and a dark (Evening
/// Kitchen) value in Assets.xcassets. Colour never carries meaning alone: every warning also has
/// words and a symbol (DR-9).
enum Palette {
    static let background = Color("background")
    static let surface = Color("surface")
    static let ink = Color("ink")
    static let secondary = Color("secondary")
    static let edge = Color("edge")
    /// "Tap here" only: main buttons, "Ate it" and the chosen tab (DR-20).
    static let action = Color("action")
    /// Text on an `action` button: white in light mode, dark in dark mode (D11).
    static let onAction = Color("onAction")
    static let calories = Color("calories")
    static let protein = Color("protein")
    static let fibre = Color("fibre")
    static let warning = Color("warning")
    static let cautionText = Color("cautionText")
    static let cautionFill = Color("cautionFill")
    static let glowMorning = Color("glowMorning")
    static let glowMidday = Color("glowMidday")
    static let glowEvening = Color("glowEvening")

    /// Every token by name, for the styles page (Design T2).
    static let all: [(name: String, color: Color)] = [
        ("background", background), ("surface", surface), ("ink", ink), ("secondary", secondary),
        ("edge", edge), ("action", action), ("onAction", onAction), ("calories", calories),
        ("protein", protein), ("fibre", fibre), ("warning", warning), ("cautionText", cautionText),
        ("cautionFill", cautionFill), ("glowMorning", glowMorning), ("glowMidday", glowMidday),
        ("glowEvening", glowEvening),
    ]
}

/// The text styles (DESIGN.md, "Type"; fonts DR-16). Sizes are at the default text size; every
/// style scales with Dynamic Type through its text style. Every number uses fixed-width digits.
enum TextRole: String, CaseIterable, Sendable {
    /// Greeting line: Bricolage Grotesque 15 pt semibold, upper case, +0.04 em.
    case greeting
    /// Section title ("Today's plan", "Recent"): Bricolage Grotesque 20 pt bold.
    case sectionTitle
    /// Answer line on the "What do I eat now?" card: Bricolage Grotesque 22 pt bold.
    case answer
    /// Slim numbers line, row titles, buttons: SF Pro 17 pt semibold.
    case headline
    /// Body: SF Pro 17 pt regular.
    case body
    /// Row detail, chips: SF Pro 15 pt regular.
    case detail
    /// Small labels: SF Pro 13 pt regular.
    case small
    /// Ring centre number (open screen): SF Pro 22 pt bold.
    case ringNumber
}

extension View {
    /// Sets one of DESIGN.md's text styles.
    func textRole(_ role: TextRole) -> some View {
        modifier(TextRoleModifier(role: role))
    }
}

private struct TextRoleModifier: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let role: TextRole

    func body(content: Content) -> some View {
        switch role {
        case .greeting:
            let font = Brand.font(size: 15, weight: 600, style: .subheadline, dynamicTypeSize)
            content.font(Font(font)).monospacedDigit()
                .textCase(.uppercase).tracking(font.pointSize * 0.04)
        case .sectionTitle:
            content.font(Font(Brand.font(size: 20, weight: 700, style: .title3, dynamicTypeSize))).monospacedDigit()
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
