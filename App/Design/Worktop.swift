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

/// DR-41 (owner, 14 December 2026: "the background still doesn't look very textured ... as though the food is
/// scattered across some kind of tabletop"): a real photograph of pale honed stone lies under the grain, as wide as
/// the screen (no repeat). It is grey only: on the light page it darkens the page's own colour, on the dark page it
/// lightens it, so the stone keeps the colour of the time of day (D11). `worktopStone` has a light and a dark picture
/// (`tools/worktop/stone.swift` makes them); `PlaceTests` reads them and checks the words on the page against them.
struct WorktopStone: View {
    static let name = "worktopStone"
    @Environment(\.colorScheme) private var scheme
    /// "Increase Contrast" (Settings > Accessibility): a plain page.
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if contrast != .increased, Strewn.has(Self.name) {
            Color.clear
                .overlay { Image(Self.name).resizable().scaledToFill() }
                .clipped()
                .blendMode(scheme == .dark ? .screen : .multiply)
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

/// DR-42: food lies on the worktop, as in a food photograph from above (owner, 14 December 2026: "lay-flat food
/// images ... a little messier"). Two groups lie in two corners of the screen and are cut by its edges: one in the
/// top right corner, behind the camera and the clock ("move it all the way over to the top right corner of the
/// phone"), one in the bottom left corner. Like lies with like, with bare stone between. Small bits lie over the
/// whole page ("bits and pieces and crumbs ... spread around the place"). Breakfast things in the morning, fresh
/// things at midday, things for cooking dinner in the evening. The pictures are made by AI from general words only
/// (`tools/worktop/README.md`) and are in `Assets.xcassets`: "lay-<time>-top", "lay-<time>-corner" and
/// "lay-<time>-crumbs-1" to "-8", each with a dark-room version for the dark page. No picture, no food.
enum Strewn {
    /// The pictures of small bits for each time of day: each holds one small spill and a few strays.
    static let bitPictures = 8

    /// True when the picture is in the app.
    static func has(_ asset: String) -> Bool { UIImage(named: asset) != nil }

    /// The food in the screen's top right corner.
    static func topLay(_ part: DayPart) -> String? {
        let name = "lay-\(part)-top"
        return has(name) ? name : nil
    }

    /// The food in the screen's bottom left corner.
    static func cornerLay(_ part: DayPart) -> String? {
        let name = "lay-\(part)-corner"
        return has(name) ? name : nil
    }

    /// The small bits that lie over the whole page. Only the ones in `Assets.xcassets`.
    static func crumbs(_ part: DayPart) -> [String] {
        (1...bitPictures).map { "lay-\(part)-crumbs-\($0)" }.filter(has)
    }

    /// The open phone: one wide page.
    static func open(_ page: CGSize) -> Bool { page.width > 700 }

    /// Where the top right food lies on a page: past the right edge and the top edge, so the screen cuts it. On the
    /// open phone more is cut at the top, so the food stays above the first line of words. A picture holds its own
    /// size in points; every picture has one scale, so a lemon is as big as a tomato.
    static func topFrame(picture: CGSize, page: CGSize) -> CGRect {
        CGRect(x: page.width + 22 - picture.width, y: -picture.height * (open(page) ? 0.25 : 0.12),
               width: picture.width, height: picture.height)
    }

    /// Where the bottom left food lies: past the left edge and the bottom edge. The open phone has room: the food is
    /// a little larger there. `band`: the top of the first button pinned under the page, when the page has one
    /// (Eat's "Log food"): the food lies whole just above the button, clear of it.
    static func cornerFrame(picture: CGSize, page: CGSize, band: CGFloat?) -> CGRect {
        let zoom: CGFloat = open(page) ? 1.2 : 1
        let size = CGSize(width: picture.width * zoom, height: picture.height * zoom)
        let bottom = band.map { min($0, page.height) - bandFade } ?? page.height + size.height * 0.08
        return CGRect(x: -14, y: bottom - size.height, width: size.width, height: size.height)
    }

    /// The clear stone between the corner's food and a pinned button under it.
    static let bandFade: CGFloat = 20
}

/// DR-42: what a page tells its worktop, so that words never stand on food: where words stand on the page, and
/// where a band of buttons is pinned under it.
struct PageFacts {
    var words: [Anchor<CGRect>] = []
    var band: Anchor<CGRect>?
}

struct PageFactsKey: PreferenceKey {
    static var defaultValue: PageFacts { PageFacts() }

    static func reduce(value: inout PageFacts, nextValue: () -> PageFacts) {
        let next = nextValue()
        value.words += next.words
        value.band = value.band ?? next.band
    }
}

extension View {
    /// DR-42: these words stand on the bare page (not in a box). The worktop keeps its food away from them: no
    /// small bit lies under them, and over a large piece they get a small plate. `onPage()` does this for words.
    func wordsOnStone(_ onStone: Bool = true) -> some View {
        transformAnchorPreference(key: PageFactsKey.self, value: .bounds) { facts, bounds in
            if onStone { facts.words.append(bounds) }
        }
    }

    /// DR-42, DR-45: these are the buttons pinned under the page (not a Logged bar that comes and goes above them):
    /// the corner's food lies above them, and no small bit lies under them.
    func pinnedBand() -> some View {
        transformAnchorPreference(key: PageFactsKey.self, value: .bounds) { facts, bounds in facts.band = bounds }
    }

    /// DR-42: food that lies on the stone. One window at the top left lights all of it (owner, 14 December 2026: "a
    /// soft diffuse light coming from a single direction"): the pictures are lit from there, and each piece throws a
    /// tight shadow where it touches the stone and a long soft one away from the window, to the bottom right.
    func liesOnStone() -> some View { modifier(StoneShadow(crumbs: false)) }
}

/// DR-42: the shadows that food throws on the stone, away from the window at the top left. On the dark page (owner,
/// 14 December 2026: not a dimmer picture, but "deeper shadows on the food ... it needs to look as though it belongs
/// there") the pictures have their own dark-room versions in `Assets.xcassets`, and the shadows on the stone are
/// deeper too: a dark stone shows only a strong shadow.
struct StoneShadow: ViewModifier {
    /// The loose small bits: one short shadow.
    let crumbs: Bool
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        if crumbs {
            content.shadow(color: .black.opacity(dark ? 0.70 : 0.22), radius: 1.5, x: 1, y: 1.5)
        } else {
            content
                // Where the food touches the stone.
                .shadow(color: .black.opacity(dark ? 0.80 : 0.34), radius: dark ? 2 : 1.5, x: 1.5, y: 2)
                // The long soft one, to the bottom right.
                .shadow(color: .black.opacity(dark ? 0.62 : 0.26), radius: dark ? 13 : 11, x: 10, y: 11)
        }
    }
}

/// DR-42: which parts of a food picture hold food: a coarse grid read once from the picture itself, so the worktop
/// knows when words cross a piece of food and not only the clear space round it.
struct FoodShape: Sendable {
    /// One cell for about each 6 points.
    let across: Int, down: Int
    let solid: [Bool]

    /// The share of the words' space that lies on food, when the picture fills `frame` (0 to 1).
    func cover(of words: CGRect, in frame: CGRect) -> Double {
        guard words.intersects(frame), words.width > 0, words.height > 0, frame.width > 0, frame.height > 0 else { return 0 }
        var on = 0, all = 0
        for y in stride(from: words.minY + 2, to: words.maxY, by: 4) {
            for x in stride(from: words.minX + 2, to: words.maxX, by: 4) {
                all += 1
                guard frame.contains(CGPoint(x: x, y: y)) else { continue }
                let column = min(across - 1, Int((x - frame.minX) / frame.width * CGFloat(across)))
                let row = min(down - 1, Int((y - frame.minY) / frame.height * CGFloat(down)))
                if solid[row * across + column] { on += 1 }
            }
        }
        return all == 0 ? 0 : Double(on) / Double(all)
    }

    @MainActor private static var known: [String: FoodShape] = [:]

    /// The picture's shape; the dark-room version has its own.
    @MainActor static func of(_ asset: String, dark: Bool) -> FoodShape? {
        let key = asset + (dark ? "-dark" : "")
        if let shape = known[key] { return shape }
        let look = UITraitCollection(userInterfaceStyle: dark ? .dark : .light)
        guard let image = UIImage(named: asset, in: .main, compatibleWith: look), let picture = image.cgImage,
              let shape = FoodShape(picture, points: image.size) else { return nil }
        known[key] = shape
        return shape
    }

    init?(_ picture: CGImage, points: CGSize) {
        let across = max(1, Int(points.width / 6)), down = max(1, Int(points.height / 6))
        var bytes = [UInt8](repeating: 0, count: across * down * 4)
        let drawn = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: raw.baseAddress, width: across, height: down, bitsPerComponent: 8,
                                          bytesPerRow: across * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(picture, in: CGRect(x: 0, y: 0, width: across, height: down))
            return true
        }
        guard drawn else { return nil }
        self.across = across
        self.down = down
        // More than a third of the cell is food. The rows run down, as the page does.
        solid = (0..<(across * down)).map { bytes[$0 * 4 + 3] > 85 }
    }

    init(across: Int, down: Int, solid: [Bool]) {
        self.across = across
        self.down = down
        self.solid = solid
    }
}

/// DR-42: the food on one page: the small bits, then the two corners' food, then the plates for words that cross a
/// large piece. Words never stand on food: a soft clear space opens in the small bits round each line of words on
/// the page, and where words cross a large piece (a long list that scrolls, very large text) a small plate in the
/// page's own colour comes under them, as under words to tap. With "Increase Contrast" on there is no food.
struct FoodOnStone: View {
    let topFood: Bool
    /// Where the page's words stand, and its pinned band.
    let facts: PageFacts
    @Environment(\.dayPart) private var part
    @Environment(\.dayColours) private var look
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    struct Lay: Equatable, Identifiable {
        let name: String
        let frame: CGRect
        var id: String { name }
    }

    struct Plate: Hashable {
        let frame: CGRect
        /// 0 to 1: it comes as the words move on to the food.
        let strength: Double
    }

    /// The large pictures on a page of this size.
    @MainActor static func lays(_ part: DayPart, page: CGSize, topFood: Bool, band: CGFloat?) -> [Lay] {
        var lays: [Lay] = []
        if topFood, let name = Strewn.topLay(part), let size = UIImage(named: name)?.size {
            lays.append(Lay(name: name, frame: Strewn.topFrame(picture: size, page: page)))
        }
        if let name = Strewn.cornerLay(part), let size = UIImage(named: name)?.size {
            lays.append(Lay(name: name, frame: Strewn.cornerFrame(picture: size, page: page, band: band)))
        }
        return lays
    }

    /// A plate for each line of words that crosses food. With 4% of the words' space on food the plate is whole.
    /// DR-45: `foot`: where the page's rows are gone (the top of the pinned buttons, or the screen's bottom edge). A
    /// plate fades out with its words above it; words pinned below it keep their plate.
    static func plates(words: [CGRect], food: [(frame: CGRect, shape: FoodShape)], foot: CGFloat = .infinity)
        -> [Plate] {
        words.compactMap { line in
            let cover = food.map { $0.shape.cover(of: line, in: $0.frame) }.max() ?? 0
            let shows = line.minY >= foot ? 1 : FootFade.shows(at: line.midY, foot: foot)
            guard cover > 0, shows > 0 else { return nil }
            return Plate(frame: line.insetBy(dx: -8, dy: -4), strength: min(1, cover * 25) * shows)
        }
    }

    var body: some View {
        if contrast != .increased {
            GeometryReader { box in
                // In the page's own points.
                let words = facts.words.map { box[$0] }
                let lays = Self.lays(part, page: box.size, topFood: topFood, band: facts.band.map { box[$0].minY })
                let crumbs = Strewn.crumbs(part)
                if !crumbs.isEmpty {
                    // DR-45: a pinned button has no band behind it, so no small bit lies under the button either.
                    CrumbsLayer(names: crumbs).mask { ClearOfWords(words: words + (facts.band.map { [box[$0]] } ?? [])) }
                }
                ForEach(lays) { lay in
                    Image(lay.name).resizable()
                        .frame(width: lay.frame.width, height: lay.frame.height)
                        .liesOnStone()
                        .position(x: lay.frame.midX, y: lay.frame.midY)
                }
                let food = lays.compactMap { lay in FoodShape.of(lay.name, dark: scheme == .dark).map { (lay.frame, $0) } }
                // DR-45: the rows fade out above the pinned buttons, or at the screen's bottom edge.
                let foot = facts.band.map { box[$0].minY }
                    ?? box.size.height - FootFade.parts(under: box.safeAreaInsets.bottom).gone
                ForEach(Self.plates(words: words, food: food, foot: foot), id: \.self) { plate in
                    RoundedRectangle(cornerRadius: 10).fill(look.page)
                        .opacity(plate.strength)
                        .frame(width: plate.frame.width, height: plate.frame.height)
                        .position(x: plate.frame.midX, y: plate.frame.midY)
                }
            }
            // Pictures, not words.
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        }
    }
}

/// DR-42: no small bit lies under words on the page: the bits show everywhere but in a soft clear space round each
/// line of words.
struct ClearOfWords: View {
    let words: [CGRect]
    /// Clear room round the words, and how soft its edge is, in points.
    static let room: CGFloat = 6, soft: CGFloat = 4

    /// The clear space for one line of words.
    static func space(_ line: CGRect) -> CGRect { line.insetBy(dx: -room, dy: -room / 2) }

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            guard !words.isEmpty else { return }
            var holes = Path()
            for line in words { holes.addRoundedRect(in: Self.space(line), cornerSize: CGSize(width: 8, height: 8)) }
            context.blendMode = .destinationOut
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: Self.soft))
                layer.fill(holes, with: .color(.black))
            }
        }
    }
}

/// DR-42 (owner, 14 December 2026: "a bit more random"): the small bits do not repeat in a pattern. A few copies of
/// the bits' pictures lie at places, turns and sizes that a fixed chance picks, so a page looks the same each time.
struct CrumbsLayer: View {
    let names: [String]

    struct Place: Equatable {
        /// Which picture.
        let picture: Int
        /// The middle, as a share of the page's width and height.
        let x: Double, y: Double
        let turn: Double
        let scale: Double
        let flipped: Bool
    }

    /// One picture for about each 26,000 square points, at any place: some parts of the page get many bits and some
    /// get none. Each picture comes once before any comes again, in a mixed order.
    static func places(width: CGFloat, height: CGFloat, pictures: Int) -> [Place] {
        guard pictures > 0 else { return [] }
        let count = max(4, Int((width * height / 26_000).rounded()))
        var chance = Chance(seed: UInt64(width.rounded()) &* 31 &+ UInt64(height.rounded()))
        var order: [Int] = []
        return (0..<count).map { _ in
            if order.isEmpty {
                order = Array(0..<pictures)
                for index in order.indices.reversed() where index > 0 {
                    order.swapAt(index, Int(chance.next() * Double(index + 1)))
                }
            }
            return Place(picture: order.removeLast(), x: chance.next(), y: chance.next(), turn: chance.next() * 360,
                         scale: 0.6 + chance.next() * 0.45, flipped: chance.next() < 0.5)
        }
    }

    /// A small fixed-chance maker (SplitMix64): the same numbers for the same seed.
    struct Chance {
        var state: UInt64
        init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
        mutating func next() -> Double {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            z ^= z >> 31
            return Double(z >> 11) / Double(1 << 53)
        }
    }

    var body: some View {
        GeometryReader { box in
            ZStack {
                let places = Self.places(width: box.size.width, height: box.size.height, pictures: names.count)
                ForEach(Array(places.enumerated()), id: \.offset) { _, place in
                    Image(names[place.picture])
                        .scaleEffect(x: place.flipped ? -place.scale : place.scale, y: place.scale)
                        .rotationEffect(.degrees(place.turn))
                        .position(x: box.size.width * place.x, y: box.size.height * place.y)
                }
            }
            .frame(width: box.size.width, height: box.size.height)
            // One shadow for all, after the turns: the light stays at the top left.
            .compositingGroup()
            .modifier(StoneShadow(crumbs: true))
        }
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
