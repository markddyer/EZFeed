import SwiftUI

/// DR-41: the page is a kitchen worktop seen from above. A fine stone grain lies over every page: three grey tiles
/// that repeat with no seam, of three sizes, so the eye finds no pattern. A tile holds only black or white with a
/// small alpha, so the stone takes the page's own colour at each time of day (D11). Boxes, sheets, the bands of
/// buttons and the tab bar stay plain: words in them never stand on the grain. `tools/worktop/grain.py` makes the
/// tiles; `PlaceTests` reads them and checks the words on the page against the darkest and lightest stone.
struct WorktopGrain: View {
    /// The tiles, the widest first. Their widths in points: 1024 (veins), 640 (flecks), 256 (fine grain).
    static let tiles = ["worktopVeins", "worktopFlecks", "worktopGrain"]

    /// "Increase Contrast" (Settings > Accessibility): a plain page.
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if contrast != .increased {
            ZStack {
                ForEach(Self.tiles, id: \.self) { Image($0).resizable(resizingMode: .tile) }
            }
            // A picture, not words.
            .accessibilityHidden(true)
        }
    }
}

/// DR-42: which ingredients lie on the worktop. Morning 04:00 to 11:00, midday to 17:00, then evening, as the colours.
enum DayPart: CaseIterable, Sendable {
    case morning, midday, evening

    static func at(_ date: Date, calendar: Calendar) -> DayPart {
        switch calendar.component(.hour, from: date) {
        case 4..<11: .morning
        case 11..<17: .midday
        default: .evening
        }
    }
}

/// DR-42: a few real-looking ingredients on the worktop, beside each page's title: cut out, seen from above, lit from
/// the top left, each with one soft shadow. They move with the title and tuck under the first box and the bar's
/// buttons; words never stand on them. Breakfast things in the morning, fresh things at midday, dinner things in the
/// evening. No picture, no ingredient: never an emoji in its place. The pictures are made by AI from general words
/// only and are in `Assets.xcassets` as "strewn-<name>".
enum Strewn {
    static let names: [DayPart: [String]] = [
        .morning: ["blueberries", "orange", "strawberry", "egg", "mint"],
        .midday: ["tomato", "basil", "lemon", "olives", "cucumber", "avocado"],
        .evening: ["garlic", "rosemary", "chilli", "onion", "mushroom", "carrot"],
    ]
    /// How many can lie beside a title: the open phone has room for 5, the closed one for 3, a long title for 1.
    static let counts = [5, 3, 1]

    struct Spot: Equatable {
        /// From the left edge and the top of the row, in points.
        let x: CGFloat, y: CGFloat
        let size: CGFloat
        /// Degrees.
        let turn: Double
    }

    /// The row's width for each count. The last ingredient hangs over the page's edge.
    static func width(_ count: Int) -> CGFloat {
        switch count {
        case 5: 290
        case 3: 150
        default: 64
        }
    }

    /// Where each one lies: loose, of mixed sizes, as if dropped; none in a line.
    static func spots(_ count: Int) -> [Spot] {
        switch count {
        case 5: [Spot(x: 0, y: 10, size: 46, turn: -14), Spot(x: 58, y: -22, size: 60, turn: 9),
                 Spot(x: 128, y: 14, size: 40, turn: 24), Spot(x: 176, y: -18, size: 66, turn: -8),
                 Spot(x: 250, y: 12, size: 54, turn: 17)]
        case 3: [Spot(x: 0, y: 8, size: 42, turn: -14), Spot(x: 46, y: -24, size: 62, turn: 9),
                 Spot(x: 110, y: 14, size: 50, turn: 21)]
        default: [Spot(x: 14, y: -14, size: 58, turn: 12)]
        }
    }

    /// The pictures that exist for this time of day, at most `count`. Each page starts at another one, and a page
    /// always has the same ones.
    static func pick(_ part: DayPart, page: String, count: Int, has: (String) -> Bool = Strewn.has) -> [String] {
        let all = (names[part] ?? []).map { "strewn-" + $0 }.filter(has)
        guard !all.isEmpty else { return [] }
        let start = page.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % all.count }
        return Array((all[start...] + all[..<start]).prefix(count))
    }

    /// True when the picture is in the app.
    static func has(_ asset: String) -> Bool { UIImage(named: asset) != nil }
}

struct StrewnFood: View {
    let page: String
    let count: Int
    @Environment(\.dayPart) private var part

    var body: some View {
        let names = Strewn.pick(part, page: page, count: count)
        Color.clear.frame(width: Strewn.width(count), height: 1)
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    ForEach(Array(zip(names, Strewn.spots(count))), id: \.0) { name, spot in
                        Image(name).resizable().scaledToFit()
                            .frame(width: spot.size, height: spot.size)
                            .rotationEffect(.degrees(spot.turn))
                            // One soft shadow each, away from the light (top left).
                            .shadow(color: .black.opacity(0.22), radius: 5, x: 3, y: 4)
                            .offset(x: spot.x, y: spot.y)
                    }
                }
                .frame(width: Strewn.width(count), alignment: .topLeading)
            }
            // The row ends at the page's edge, past the page's own 16 points.
            .offset(x: 16)
            // Pictures, not words.
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

/// DR-43: a kind of food on a plate, seen from above, for Eat's card ("plate-soup" in `Assets.xcassets`). Nil when
/// the picture is not in the app: the card then shows the emoji on its tint, as before.
@MainActor
enum PlatePictures {
    static func image(_ asset: String?) -> UIImage? { asset.flatMap { UIImage(named: $0) } }
}
