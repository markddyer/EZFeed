import EZFeedRules
import SwiftUI
import Testing
import UIKit
@testable import EZFeedDev

/// D11, DR-19: every screen takes the time-of-day colours, and all words can be read. The owner, 11 December 2026:
/// a colour for every tab "went a bit overboard", so the time of day is back (DR-31 keeps its five tabs).
@MainActor
struct PlaceTests {
    private func colours(_ hour: Int, _ minute: Int = 0) throws -> DayColours {
        .at(try #require(london.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: hour, minute: minute))),
            calendar: london)
    }

    @Test func dr19_morningIsBlueAndTheYellowLightGoesFirst() throws {
        let morning = try colours(8, 30)
        #expect(morning.page == Palette.pageMorning)
        #expect(morning.sun == 1 && morning.dawn == 1)
        // Dim yellow over charcoal is brown (owner, 11 December 2026): it is gone before the blue starts to go.
        let late = try colours(10, 30)
        #expect(late.sun == 0 && late.dawn == 1)
        for hour in [12, 20] {
            let later = try colours(hour)
            #expect(later.page == Palette.background)
            #expect(later.sun == 0 && later.dawn == 0)
        }
    }

    /// Words 4.5 to 1 or better, at every time of day, light and dark: on the page, in a box, and on every filled part.
    /// DR-41: the page is stone: a photograph of stone, and the three tiles of grain over it. The test reads the
    /// pictures themselves. Each check on the page runs on the plain colour ("Increase Contrast"), on the stone (its
    /// mean), on the stone's worst 1% (the darkest on the light page, the lightest on the dark page), and on the stone
    /// with the deepest mark of every tile on one point. Ink: 4.5 to 1 on all of them. Quiet words: 4.5 to 1 on the
    /// plain colour and on the stone, 3 to 1 on its worst points (specks smaller than a letter's stroke).
    /// DR-44: a box is frosted glass, so the check in a box also runs with the darkest and the lightest food behind it,
    /// for ink, quiet words, caution words and words in the "tap here" colour ("See fixes", "NHS advice").
    @Test func dr19_dr41_dr44_allWordsCanBeRead() throws {
        for look in [UIUserInterfaceStyle.light, .dark] {
            func check(_ words: Color, on back: [CGFloat], least: Double = 4.5, _ name: String) {
                let value = Self.contrast(Self.over(Self.parts(words, look), back), back)
                #expect(value >= least, "\(look == .dark ? "dark" : "light") \(name): \(value)")
            }
            func flat(_ colour: Color, over back: [CGFloat]) -> [CGFloat] { Self.over(Self.parts(colour, look), back) }
            let marks = try WorktopGrain.tiles.map { try Self.marks($0, look) }
            let photo = try Self.stone(look)
            // The photograph darkens the light page and lightens the dark page (`WorktopStone`).
            func lies(_ grey: CGFloat, on colour: [CGFloat]) -> [CGFloat] {
                colour.map { look == .dark ? 1 - (1 - $0) * (1 - grey) : $0 * grey }
            }
            func stone(_ colour: [CGFloat]) -> [(name: String, colour: [CGFloat], worst: Bool)] {
                let mean = lies(photo.mean, on: colour)
                return [("plain", colour, false),
                        ("stone", mean, false),
                        ("worst 1% of the stone", lies(photo.worst, on: colour), true),
                        ("stone with every dark mark", marks.reduce(mean) { Self.over([0, 0, 0, $1.dark], $0) }, true),
                        ("stone with every light mark", marks.reduce(mean) { Self.over([1, 1, 1, $1.light], $0) }, true)]
            }
            // DR-44: a box is its own colour at `BoxBack.strength` over what lies behind it, out of focus.
            func box(_ colour: Color, over back: [CGFloat]) -> [CGFloat] {
                var glass = Self.parts(colour, look)
                glass[3] = BoxBack<Rectangle>.strength
                return Self.over(glass, back)
            }
            for (index, day) in DayColours.all.enumerated() {
                let name = ["morning", "midday", "evening"][index]
                let plain = Array(Self.parts(day.page, look).prefix(3))
                for (grain, page, worst) in stone(plain) {
                    let place = "the \(name) page, \(grain)"
                    check(Palette.ink, on: page, "ink on \(place)")
                    check(day.skyQuiet, on: page, least: worst ? 3 : 4.5, "quiet on \(place)")
                    // The plate hides the stone (`colouredOnPage`).
                    check(Palette.link, on: flat(Palette.pill, over: plain), "link on its plate on the \(name) page")
                    check(Palette.ink, on: flat(Palette.ghost, over: page), "outlined button on \(place)")
                    check(Palette.warning, on: flat(Palette.warningFill, over: page), "warning on \(place)")
                }
                // DR-44: in a box, with the stone behind it, and with the darkest and the lightest food behind it.
                // Each time of day has its own food.
                let food = try Self.foodPatches(look, DayPart.allCases[index])
                let behind = stone(plain).map { ($0.name, $0.colour) }
                    + [("the darkest food", food.darkest), ("the lightest food", food.lightest)]
                for (what, back) in behind {
                    let place = "a box on the \(name) page, over \(what)"
                    let glass = box(day.box, over: back)
                    check(Palette.ink, on: glass, "ink in \(place)")
                    check(day.quiet, on: glass, "quiet in \(place)")
                    check(Palette.link, on: glass, "link in \(place)")
                    // The plate has the box's plain colour under it (`pillBack`): the glass does not show through it.
                    check(Palette.link, on: flat(Palette.pill, over: Array(Self.parts(day.box, look).prefix(3))),
                          "link on its plate in \(place)")
                    check(Palette.cautionText, on: flat(Palette.cautionFill, over: glass), "caution in \(place)")
                }
                // The glow at its strongest, at the top of Eat and Today (and of every page in the morning).
                for (grain, glow, worst) in stone(flat(day.glow, over: plain)) {
                    check(Palette.ink, on: glow, "ink on the \(name) glow, \(grain)")
                    check(day.skyQuiet, on: glow, least: worst ? 3 : 4.5, "quiet on the \(name) glow, \(grain)")
                }
            }
            check(Palette.onAction, on: Array(Self.parts(Palette.action, look).prefix(3)), "filled button")
            for tile in [TileColour.type, TileColour.scan, TileColour.fridge] {
                check(.white, on: Array(Self.parts(tile, look).prefix(3)), "white on a tile")
            }
        }
    }

    /// DR-41: the stone is plain to see, and it is not loud. Each tile's deepest mark is in its range, and a tile holds
    /// only black and white. The photograph of stone is grey only; it is pale for the light page and dark for the dark
    /// page; its worst 1% is far enough from its mean to see, and not far enough to hide words.
    @Test func dr41_theStoneIsThereAndIsNotLoud() throws {
        #expect(WorktopGrain.tiles == ["worktopVeins", "worktopFlecks", "worktopGrain"])
        for look in [UIUserInterfaceStyle.light, .dark] {
            let marks = try WorktopGrain.tiles.map { try Self.marks($0, look) }
            for (tile, mark) in zip(WorktopGrain.tiles, marks) {
                let deepest = max(mark.dark, mark.light)
                #expect(deepest >= 0.03, "\(tile): too faint to see, \(deepest)")
                #expect(deepest <= 0.11, "\(tile): too loud, \(deepest)")
                #expect(mark.grey == 0, "\(tile): \(mark.grey) points are not black or white")
            }
            // On the light page the marks are dark; on the dark page they are pale.
            let (dark, light) = (marks.map(\.dark).reduce(0, +), marks.map(\.light).reduce(0, +))
            #expect(look == .light ? dark > light : light > dark)

            let photo = try Self.stone(look)
            #expect(photo.coloured == 0, "the stone's photograph has \(photo.coloured) points that are not grey")
            let step = abs(photo.mean - photo.worst)
            #expect(step >= 0.05, "the stone is too flat to see: \(step)")
            #expect(step <= 0.18, "the stone is too loud: \(step)")
            if look == .light {
                #expect(photo.mean >= 0.84 && photo.mean <= 0.93, "the light stone's mean: \(photo.mean)")
            } else {
                #expect(photo.mean >= 0.03 && photo.mean <= 0.10, "the dark stone's mean: \(photo.mean)")
            }
        }
    }

    /// Owner, 11 December 2026: only Today had the new morning colours; the other screens named the old ones. So no
    /// screen names the page, box or quiet text colour itself, and none puts the action colour on words.
    @Test func dr19_noScreenNamesItsOwnPageOrBoxColour() throws {
        let app = projectRoot.appending(path: "App")
        let files = try #require(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" && !["Design", "Dev"].contains($0.deletingLastPathComponent().lastPathComponent) }
        #expect(files.count > 40)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for old in ["Palette.background", "Palette.surface", "foregroundStyle(Palette.secondary",
                        "foregroundStyle(Palette.action)"] {
                #expect(!text.contains(old), "\(file.lastPathComponent): \(old)")
            }
        }
    }

    /// Owner, 11 December 2026: a new idea shows its own photo. It is kept on the phone only, in the cache folder.
    /// DR-33 (owner, 11 December 2026): never half a card; an even number across the open phone, round the fold.
    /// CI, 11 December 2026: tests and screenshots (a fixed clock) hold the glow still; the real app's glow drifts.
    @Test func dr32_aFixedClockHoldsTheGlowStill() {
        #expect(GlowBackground.moves(reduceMotion: false, clock: nil))
        #expect(!GlowBackground.moves(reduceMotion: false, clock: Date(timeIntervalSince1970: 0)))
        #expect(!GlowBackground.moves(reduceMotion: true, clock: nil))
        #expect(AppLaunch.real.clock == nil)
    }

    @Test func dr33_newIdeasShowOnlyWholeCards() {
        #expect(NewThisWeekSection.across(350) == 1) // closed: 382 points less the page's edges
        #expect(NewThisWeekSection.across(353) == 1) // one app of two on the open phone
        #expect(NewThisWeekSection.across(605) == 2) // laptop pose
        #expect(NewThisWeekSection.across(835) == 4) // open
    }

    @Test func dr31_anIdeaPhotoIsKeptOnThePhoneOnly() async throws {
        let link = "https://example.com/recipes/made-up-\(UUID())"
        #expect(IdeaPhotos.kept(link) == nil)
        let data = try #require(SamplePhotos.dish(link))
        IdeaPhotos.keep(data, for: link)
        #expect(IdeaPhotos.kept(link) == data)
        #expect(IdeaPhotos.folder.path().contains("/Caches/"))
        let model = await sampleModel(.week)
        let idea = try #require(model.newThisWeek?.ideas.first)
        #expect(await model.ideaPhoto(idea) != nil)
    }

    // MARK: The worktop's tiles (DR-41)

    /// The strongest dark mark and the strongest light mark in one tile, as alpha (0 to 1), read from the picture the
    /// app shows. `grey`: points that are not black or white.
    private static func marks(_ tile: String, _ look: UIUserInterfaceStyle) throws -> (dark: CGFloat, light: CGFloat, grey: Int) {
        let image = try #require(UIImage(named: tile, in: .main, compatibleWith: UITraitCollection(userInterfaceStyle: look)))
        let picture = try #require(image.cgImage)
        let (width, height) = (picture.width, picture.height)
        var points = [UInt8](repeating: 0, count: width * height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try points.withUnsafeMutableBytes { bytes in
            let context = try #require(CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                                 bytesPerRow: width * 4, space: space,
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        var (dark, light, grey) = (0, 0, 0)
        for start in stride(from: 0, to: points.count, by: 4) {
            let alpha = Int(points[start + 3])
            guard alpha > 0 else { continue }
            // The colours are multiplied by the alpha: white is (alpha, alpha, alpha), black is (0, 0, 0).
            let colour = (0..<3).map { Int(points[start + $0]) }
            if colour.allSatisfy({ $0 <= 1 }) {
                dark = max(dark, alpha)
            } else if colour.allSatisfy({ abs($0 - alpha) <= 1 }) {
                light = max(light, alpha)
            } else {
                grey += 1
            }
        }
        return (CGFloat(dark) / 255, CGFloat(light) / 255, grey)
    }

    /// A picture from the app, as the points the app shows: red, green, blue, alpha, the colours multiplied by the alpha.
    static func points(_ name: String, _ look: UIUserInterfaceStyle) throws -> (width: Int, height: Int, bytes: [UInt8]) {
        let image = try #require(UIImage(named: name, in: .main, compatibleWith: UITraitCollection(userInterfaceStyle: look)))
        let picture = try #require(image.cgImage)
        let (width, height) = (picture.width, picture.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        try bytes.withUnsafeMutableBytes { raw in
            let context = try #require(CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                                 bytesPerRow: width * 4, space: space,
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return (width, height, bytes)
    }

    /// DR-41: the photograph of stone for one look, as grey from 0 to 1: its mean, and its worst 1% for words (the
    /// darkest on the light page, the lightest on the dark page). `coloured`: points that are not grey.
    private static func stone(_ look: UIUserInterfaceStyle) throws -> (mean: CGFloat, worst: CGFloat, coloured: Int) {
        let picture = try points(WorktopStone.name, look)
        var counts = [Int](repeating: 0, count: 256)
        var coloured = 0
        for start in stride(from: 0, to: picture.bytes.count, by: 4) {
            let (red, green, blue) = (Int(picture.bytes[start]), Int(picture.bytes[start + 1]), Int(picture.bytes[start + 2]))
            if abs(red - green) > 3 || abs(green - blue) > 3 { coloured += 1 }
            counts[green] += 1
        }
        let all = picture.width * picture.height
        let mean = CGFloat(counts.enumerated().reduce(0) { $0 + $1.offset * $1.element }) / CGFloat(all) / 255
        // The level that 1% of the points are past.
        var (seen, worst) = (0, 0)
        for level in (look == .dark ? Array((0...255).reversed()) : Array(0...255)) {
            seen += counts[level]
            if seen * 100 >= all { worst = level; break }
        }
        return (mean, CGFloat(worst) / 255, coloured)
    }

    /// DR-44: what a box can have behind it, out of focus: the darkest and the lightest patch of food, 24 points
    /// square, in the large food pictures of this look and time of day (the dark page has the dark-room pictures).
    private static func foodPatches(_ look: UIUserInterfaceStyle, _ part: DayPart) throws -> (darkest: [CGFloat], lightest: [CGFloat]) {
        func light(_ colour: [CGFloat]) -> Double { contrast(colour, [0, 0, 0]) }
        var darkest: [CGFloat]?, lightest: [CGFloat]?
        do {
            for name in [Strewn.topLay(part), Strewn.cornerLay(part)].compactMap({ $0 }) {
                let picture = try points(name, look)
                let side = 72  // 24 points at 3x
                for top in stride(from: 0, to: picture.height - side, by: side / 2) {
                    for left in stride(from: 0, to: picture.width - side, by: side / 2) {
                        var sums = [0, 0, 0, 0]
                        for y in top..<(top + side) {
                            let row = (y * picture.width + left) * 4
                            for x in 0..<side {
                                for channel in 0..<4 { sums[channel] += Int(picture.bytes[row + x * 4 + channel]) }
                            }
                        }
                        // Food fills the patch.
                        guard sums[3] >= side * side * 250 else { continue }
                        let colour = (0..<3).map { CGFloat(sums[$0]) / CGFloat(sums[3]) }
                        if darkest.map({ light(colour) < light($0) }) ?? true { darkest = colour }
                        if lightest.map({ light(colour) > light($0) }) ?? true { lightest = colour }
                    }
                }
            }
        }
        return (try #require(darkest), try #require(lightest))
    }

    // MARK: Contrast (WCAG 2)

    private static func parts(_ colour: Color, _ look: UIUserInterfaceStyle) -> [CGFloat] {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(colour).resolvedColor(with: UITraitCollection(userInterfaceStyle: look)).getRed(&r, green: &g, blue: &b, alpha: &a)
        return [r, g, b, a]
    }

    private static func over(_ top: [CGFloat], _ back: [CGFloat]) -> [CGFloat] {
        (0..<3).map { top[$0] * top[3] + back[$0] * (1 - top[3]) }
    }

    private static func contrast(_ a: [CGFloat], _ b: [CGFloat]) -> Double {
        func light(_ colour: [CGFloat]) -> Double {
            let line = colour.map { $0 <= 0.04045 ? Double($0) / 12.92 : pow((Double($0) + 0.055) / 1.055, 2.4) }
            return 0.2126 * line[0] + 0.7152 * line[1] + 0.0722 * line[2]
        }
        let (high, low) = (max(light(a), light(b)), min(light(a), light(b)))
        return (high + 0.05) / (low + 0.05)
    }

    /// DR-46 (owner, 14 December 2026: "a way to choose whether or not I use light or dark mode rather than have it
    /// automatically happen"): Me > Settings has "Auto", "Light" and "Dark". The phone keeps the choice.
    @Test func dr46_theOwnerChoosesLightOrDark() throws {
        #expect(Appearance.allCases.map(\.name) == ["Auto", "Light", "Dark"])
        #expect(Appearance.auto.scheme == nil)  // as the phone is set
        #expect(Appearance.light.scheme == .light)
        #expect(Appearance.dark.scheme == .dark)
        // The whole app follows it, with its sheets; "Auto" is the start.
        let root = try String(contentsOf: projectRoot.appending(path: "App/RootView.swift"), encoding: .utf8)
        #expect(root.contains("@AppStorage(Appearance.key) private var appearance = Appearance.auto"))
        #expect(root.contains(".preferredColorScheme(appearance.scheme)"))
        let me = try String(contentsOf: projectRoot.appending(path: "App/Screens/MeView.swift"), encoding: .utf8)
        #expect(me.contains("Picker(ScreenLines.appearance, selection: $appearance)"))
        // The phone keeps it: it is not a stored field (E26: the stored data did not change).
        let schema = try String(contentsOf: projectRoot.appending(path: "Schema/ezfeed-schema.json"), encoding: .utf8)
        #expect(!schema.lowercased().contains("appearance"))
        // A screen reads `colorScheme`, which follows the choice; no screen asks the phone's own setting.
        for file in try swiftFiles(in: "App") {
            let source = try String(contentsOf: file, encoding: .utf8)
            #expect(!source.contains("UITraitCollection.current"), "\(file.lastPathComponent)")
            #expect(!source.contains("UIScreen.main.traitCollection"), "\(file.lastPathComponent)")
        }
    }
}

/// Every Swift file under one of the project's folders.
func swiftFiles(in folder: String) throws -> [URL] {
    let root = projectRoot.appending(path: folder)
    let all = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
    let files = all.filter { $0.pathExtension == "swift" }
    try #require(!files.isEmpty)
    return files
}

/// DR-31: a small picture beside each food.
@MainActor
struct FoodPictureTests {
    @Test func dr31_theMainFoodGivesThePicture() {
        #expect(FoodPicture.of("Yogurt, low fat, toffee").emoji == "🥣" || FoodPicture.of("Yogurt, low fat, toffee").tint == .dairy)
        #expect(FoodPicture.of("Apples, eating, raw").emoji == "🍎")
        #expect(FoodPicture.of("Made-up red lentil soup").emoji == "🍲")
        #expect(FoodPicture.of("Potatoes, boiled").emoji == "🥔")
        #expect(FoodPicture.of("Zorblatt") == .other)
    }

    /// The picture for "no idea" is the exception, not the rule.
    @Test func dr31_mostFoodsOfTheTableHaveAPicture() async throws {
        let model = await sampleModel(.week)
        let foods = model.planFoods.map(\.food)
        #expect(foods.count > 10)
        for food in foods { #expect(FoodPicture.of(food.name, group: food.group) != .other, "\(food.name)") }
    }
}

/// DR-42, DR-43, DR-44: the food on the worktop, the plate on Eat's card, and the frosted boxes.
@MainActor
struct WorktopPictureTests {
    private static let closed = CGSize(width: 466, height: 678)
    private static let open = CGSize(width: 951, height: 669)

    @Test func dr42_theFoodFollowsTheTimeOfDay() throws {
        func part(_ hour: Int) throws -> DayPart {
            .at(try #require(london.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: hour))), calendar: london)
        }
        #expect(try part(3) == .evening)
        #expect(try part(4) == .morning)
        #expect(try part(10) == .morning)
        #expect(try part(11) == .midday)
        #expect(try part(16) == .midday)
        #expect(try part(17) == .evening)
        // Every time of day has its own food: the two corners and the eight pictures of small bits.
        var names: Set<String> = []
        for part in DayPart.allCases {
            let large = [try #require(Strewn.topLay(part)), try #require(Strewn.cornerLay(part))]
            let bits = Strewn.crumbs(part)
            #expect(bits.count == Strewn.bitPictures, "\(part): \(bits.count) pictures of small bits")
            for name in large + bits {
                #expect(names.insert(name).inserted)
                // One scale for all: a picture's points are its pixels by 3.
                #expect(try #require(UIImage(named: name)).scale == 3, "\(name)")
            }
            // The large ones are large and the bits are small.
            for name in large { #expect(try #require(UIImage(named: name)).size.width >= 250, "\(name)") }
            for name in bits { #expect(try #require(UIImage(named: name)).size.width <= 260, "\(name)") }
        }
        #expect(names.count == 30)
    }

    /// Owner, 14 December 2026: in dark mode "deeper shadows on the food ... it needs to look as though it belongs
    /// there". Each picture has its own dark-room version: less light on the food, not the light picture again.
    @Test func dr42_theDarkPageHasDarkRoomPictures() throws {
        func light(_ name: String, _ look: UIUserInterfaceStyle) throws -> Double {
            let picture = try PlaceTests.points(name, look)
            var (sum, alpha) = (0, 0)
            for start in stride(from: 0, to: picture.bytes.count, by: 4) {
                sum += Int(picture.bytes[start]) + Int(picture.bytes[start + 1]) + Int(picture.bytes[start + 2])
                alpha += Int(picture.bytes[start + 3])
            }
            return Double(sum) / Double(max(alpha, 1)) / 3
        }
        for part in DayPart.allCases {
            let names = [Strewn.topLay(part), Strewn.cornerLay(part)].compactMap { $0 } + Strewn.crumbs(part)
            for name in names {
                let (day, night) = (try light(name, .light), try light(name, .dark))
                #expect(night < day * 0.92, "\(name): the dark-room picture is not darker, \(night) and \(day)")
                #expect(night > day * 0.35, "\(name): the dark-room picture is too dark to see, \(night) and \(day)")
            }
        }
    }

    @Test func dr42_noPictureNoFood() {
        #expect(!Strewn.has("lay-made-up-name"))
        #expect(PlatePictures.image("plate-made-up-name") == nil)
        // No large picture: nothing is laid, and nothing is asked of the page.
        #expect(FoodOnStone.plates(words: [CGRect(x: 0, y: 0, width: 100, height: 20)], food: []).isEmpty)
    }

    /// Owner, 14 December 2026: food in two corners of the screen, cut by its edges: the top right corner "of the
    /// phone", and the bottom left corner.
    @Test func dr42_theFoodLiesInTwoCorners() throws {
        for part in DayPart.allCases {
            let (topName, cornerName) = (try #require(Strewn.topLay(part)), try #require(Strewn.cornerLay(part)))
            let top = try #require(UIImage(named: topName)).size
            let corner = try #require(UIImage(named: cornerName)).size
            for page in [Self.closed, Self.open] {
                let name = "\(part), \(Int(page.width)) wide"
                let high = Strewn.topFrame(picture: top, page: page)
                #expect(high.size == top, "\(name): the top food keeps its size")
                #expect(high.maxX > page.width && high.maxX < page.width + 40, "\(name): past the right edge")
                #expect(high.minY < 0 && high.minY > -top.height / 3, "\(name): past the top edge")
                // The open phone has wider pages: the food ends before the middle of the screen.
                #expect(high.minX > (Strewn.open(page) ? page.width / 2 : 0), "\(name): the top food is too wide")

                let low = Strewn.cornerFrame(picture: corner, page: page, band: nil)
                #expect(low.minX < 0 && low.minX > -40, "\(name): past the left edge")
                #expect(low.maxY > page.height && low.maxY < page.height + corner.height / 4, "\(name): past the bottom edge")
                #expect(low.width == corner.width * (Strewn.open(page) ? 1.2 : 1), "\(name): the corner's size")
                // Bare stone between the two.
                #expect(!high.intersects(low), "\(name): the two lie on each other")

                // Eat: the food lies whole above the band of buttons pinned under the page.
                let lifted = Strewn.cornerFrame(picture: corner, page: page, band: page.height - 90)
                #expect(lifted.maxY == page.height - 90 - Strewn.bandFade, "\(name): above the band")
                #expect(lifted.size == low.size)
            }
        }
    }

    /// DR-42: words never stand on food. A soft clear space opens in the small bits round each line of words on the
    /// page; where words cross a large piece, a plate in the page's colour comes under them.
    @Test func dr42_wordsNeverStandOnFood() throws {
        // A picture of 60 by 60 points with food in its right half only.
        let shape = FoodShape(across: 10, down: 10, solid: (0..<100).map { $0 % 10 >= 5 })
        let frame = CGRect(x: 100, y: 100, width: 60, height: 60)
        let onFood = CGRect(x: 135, y: 110, width: 20, height: 16)
        let onClear = CGRect(x: 102, y: 110, width: 20, height: 16)
        let away = CGRect(x: 0, y: 0, width: 80, height: 16)
        #expect(shape.cover(of: onFood, in: frame) == 1)
        #expect(shape.cover(of: onClear, in: frame) == 0)
        #expect(shape.cover(of: away, in: frame) == 0)
        let half = shape.cover(of: CGRect(x: 110, y: 110, width: 40, height: 16), in: frame)
        #expect(half > 0.3 && half < 0.7)

        let plates = FoodOnStone.plates(words: [onFood, onClear, away], food: [(frame, shape)])
        #expect(plates.count == 1)
        #expect(plates.first?.strength == 1)
        // The plate is larger than the words.
        #expect(plates.first?.frame.contains(onFood) == true)
        // Words that only touch the food get a faint plate.
        let edge = FoodOnStone.plates(words: [CGRect(x: 0, y: 110, width: 132, height: 16)], food: [(frame, shape)])
        #expect(try #require(edge.first).strength < 1)

        // The clear space in the small bits is larger than the words too.
        let space = ClearOfWords.space(onFood)
        #expect(space.contains(onFood) && space.width > onFood.width && space.height > onFood.height)

        // The app's own pictures: each has food and clear space, in both looks.
        for part in DayPart.allCases {
            for name in [Strewn.topLay(part), Strewn.cornerLay(part)].compactMap({ $0 }) {
                for dark in [false, true] {
                    let real = try #require(FoodShape.of(name, dark: dark))
                    let food = real.solid.filter { $0 }.count
                    #expect(food > real.solid.count / 10 && food < real.solid.count * 9 / 10, "\(name): \(food) of \(real.solid.count)")
                }
            }
        }

        // Every word with a text style tells the page where it stands; in a box it does not (the box hides the food).
        let theme = try String(contentsOf: projectRoot.appending(path: "App/Design/Theme.swift"), encoding: .utf8)
        #expect(theme.contains("styled(content).wordsOnStone(onStone)"))
        let place = try String(contentsOf: projectRoot.appending(path: "App/Design/Place.swift"), encoding: .utf8)
        #expect(place.contains("environment(\\.onStone, false)"))
        #expect(place.contains("backgroundPreferenceValue(PageFactsKey.self)"))
    }

    /// Owner, 14 December 2026: the small bits lie "spread around the place ... a bit more random", not in a pattern.
    /// A fixed chance places them, so a page looks the same each time.
    @Test func dr42_theSmallBitsLieAtRandom() {
        for page in [Self.closed, Self.open] {
            let places = CrumbsLayer.places(width: page.width, height: page.height, pictures: Strewn.bitPictures)
            #expect(places == CrumbsLayer.places(width: page.width, height: page.height, pictures: Strewn.bitPictures))
            #expect(places.count == Int((page.width * page.height / 26_000).rounded()))
            // Each picture comes once before any comes again.
            #expect(Set(places.prefix(Strewn.bitPictures).map(\.picture)).count == Strewn.bitPictures)
            // No rows and no columns: no two share a place across or down.
            #expect(Set(places.map { Int($0.x * 1000) }).count == places.count)
            #expect(Set(places.map { Int($0.y * 1000) }).count == places.count)
            #expect(places.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) && (0.6...1.05).contains($0.scale) })
            // Some are turned over, some are not.
            #expect(places.contains { $0.flipped } && places.contains { !$0.flipped })
        }
        #expect(CrumbsLayer.places(width: 466, height: 678, pictures: 0).isEmpty)
        // The closed and the open phone do not have the same layout.
        #expect(CrumbsLayer.places(width: 466, height: 678, pictures: 8).first
            != CrumbsLayer.places(width: 951, height: 669, pictures: 8).first)
    }

    /// DR-44 (owner, 14 December 2026): the cards are "very semi-translucent", not "to the point where it affects
    /// readability". `PlaceTests.dr19_dr41_dr44_allWordsCanBeRead` checks the words; here: every card is the frosted one.
    @Test func dr44_aBoxIsFrostedGlass() throws {
        // See-through enough to see, and not more than the owner chose (his sample: 70%).
        #expect(BoxBack<Rectangle>.strength >= 0.70 && BoxBack<Rectangle>.strength <= 0.80)
        let parts = try String(contentsOf: projectRoot.appending(path: "App/Design/Parts.swift"), encoding: .utf8)
        #expect(parts.contains(".boxBack(in: .rect(cornerRadius: 22))"))
        let place = try String(contentsOf: projectRoot.appending(path: "App/Design/Place.swift"), encoding: .utf8)
        #expect(place.contains("listRowBackground(BoxBack(outline: Rectangle()))"))
        // The plate behind words to tap keeps the box's plain colour under it.
        #expect(parts.contains(".pillBack(in: .capsule)"))
        #expect(place.contains("background(.box(when: !onStone, else: .clear), in: outline)"))
        // "Reduce Transparency" and "Increase Contrast" give a plain box.
        #expect(place.contains("if reduceTransparency || contrast == .increased {"))
    }

    /// DR-45 (owner, 14 December 2026: the plain band behind "Log food" made "quite a jarring vertical line" on the
    /// open phone; "the background is so nice that it should be more visible"): nothing is behind pinned buttons, and
    /// the page's rows fade out above them.
    @Test func dr45_noBandBehindPinnedButtons() throws {
        // With "Log food" pinned (its bar: 8 + 54 + 8 points, and the screen's own 21): no row from the button's top
        // down, and a fade over the 28 points above that.
        let pinned = FootFade.parts(under: 91)
        #expect(pinned.gone == 83)
        #expect(pinned.fade == 28)
        // Nothing pinned: the rows fade out at the screen's bottom edge.
        #expect(FootFade.parts(under: 21).gone == 13)
        #expect(FootFade.parts(under: 0).gone == 0)
        #expect(FootFade.parts(under: 0).fade == 28)
        #expect(FootFade.shows(at: 100, foot: 200) == 1)
        #expect(FootFade.shows(at: 186, foot: 200) == 0.5)
        #expect(FootFade.shows(at: 200, foot: 200) == 0)

        // A plate behind words on food fades out with its words; words pinned below the foot keep theirs.
        let shape = FoodShape(across: 10, down: 10, solid: [Bool](repeating: true, count: 100))
        let food = [(frame: CGRect(x: 0, y: 0, width: 200, height: 400), shape: shape)]
        let above = CGRect(x: 20, y: 100, width: 80, height: 16)
        let fading = CGRect(x: 20, y: 278, width: 80, height: 16)  // its middle is 14 points above the foot
        let gone = CGRect(x: 20, y: 292, width: 80, height: 16)  // a row that has scrolled under the buttons
        let button = CGRect(x: 20, y: 300, width: 80, height: 54)
        let plates = FoodOnStone.plates(words: [above, fading, gone, button], food: food, foot: 300)
        #expect(plates.map(\.strength) == [1, 0.5, 1])
        #expect(plates.last?.frame.contains(button) == true)

        let place = try String(contentsOf: projectRoot.appending(path: "App/Design/Place.swift"), encoding: .utf8)
        // The pinned bar is its buttons and their space, with nothing behind them.
        #expect(place.contains("func pinnedBottom() -> some View { padding(.horizontal, 16).padding(.vertical, FootFade.into) }"))
        #expect(place.contains("func fadesAtFoot() -> some View { mask { FootFade() } }"))
        // Every page column fades by itself.
        let parts = try String(contentsOf: projectRoot.appending(path: "App/Design/Parts.swift"), encoding: .utf8)
        let column = try #require(parts.range(of: "struct PageColumn"))
        let next = try #require(parts.range(of: "\nextension View", range: column.upperBound..<parts.endIndex))
        #expect(parts[column.lowerBound..<next.lowerBound].contains(".fadesAtFoot()"))

        // Every screen with a bar pinned at the bottom: no band of the page's colour behind it (on the open phone
        // its edge is a hard line across the stone), and its rows fade.
        var screens = 0
        for file in try swiftFiles(in: "App") {
            let source = try String(contentsOf: file, encoding: .utf8)
            guard source.contains(".safeAreaInset(edge: .bottom") else { continue }
            screens += 1
            #expect(!source.contains(".background(.page)"), "\(file.lastPathComponent)")
            #expect(source.contains(".fadesAtFoot()") || source.contains("PageColumn") || source.contains("TabPage"),
                    "\(file.lastPathComponent)")
        }
        #expect(screens >= 10)

        // With no band to hide it, the corner's food lies above the pinned buttons on each of these screens.
        for name in ["Screens/EatView", "Recipes/RecipeView", "Hunt/HuntViews", "Screens/KitchenListView",
                     "Screens/CheckAndLogView", "Screens/ProfileSetupView", "Recipes/RecipeLineSheet",
                     "Meals/MealFlowView"] {
            let source = try String(contentsOf: projectRoot.appending(path: "App/\(name).swift"), encoding: .utf8)
            #expect(source.contains(".pinnedBand()"), "\(name)")
        }
        // No small bit of food lies under the pinned buttons.
        let worktop = try String(contentsOf: projectRoot.appending(path: "App/Design/Worktop.swift"), encoding: .utf8)
        #expect(worktop.contains("ClearOfWords(words: words + (facts.band.map { [box[$0]] } ?? []))"))
    }

    @Test func dr43_aPlainFoodNamesItsPlate() {
        #expect(FoodPicture.of("Made-up red lentil soup").plate == "plate-soup")
        #expect(FoodPicture.of("Porridge").plate == "plate-porridge")
        #expect(FoodPicture.of("Yogurt, low fat, toffee").plate == "plate-yogurt")
        #expect(FoodPicture.of("Apples, eating, raw").plate == "plate-fruit")
        #expect(FoodPicture.of("Bread rolls").plate == "plate-toast")
        #expect(FoodPicture.other.plate == nil)
        let names = FoodPicture.plates.map(\.name)
        #expect(Set(names).count == names.count)
        let emojis = FoodPicture.plates.flatMap(\.emojis)
        #expect(Set(emojis).count == emojis.count)
        // No picture, no plate: the card keeps its emoji.
        #expect(PlatePictures.image("plate-made-up-name") == nil)
        #expect(PlatePictures.image(nil) == nil)
    }
}
