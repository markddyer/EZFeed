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
    /// DR-41: the page has the worktop's grain, so each check on the page runs three times: on the plain colour, on the
    /// darkest stone (the deepest dark mark of every tile on one point) and on the lightest.
    @Test func dr19_dr41_allWordsCanBeRead() throws {
        for look in [UIUserInterfaceStyle.light, .dark] {
            func check(_ words: Color, on back: [CGFloat], least: Double = 4.5, _ name: String) {
                let value = Self.contrast(Self.over(Self.parts(words, look), back), back)
                #expect(value >= least, "\(look == .dark ? "dark" : "light") \(name): \(value)")
            }
            func flat(_ colour: Color, over back: [CGFloat]) -> [CGFloat] { Self.over(Self.parts(colour, look), back) }
            let marks = try WorktopGrain.tiles.map { try Self.marks($0, look) }
            func stone(_ colour: [CGFloat]) -> [(name: String, colour: [CGFloat])] {
                [("plain", colour),
                 ("darkest", marks.reduce(colour) { Self.over([0, 0, 0, $1.dark], $0) }),
                 ("lightest", marks.reduce(colour) { Self.over([1, 1, 1, $1.light], $0) })]
            }

            for (index, day) in DayColours.all.enumerated() {
                let name = ["morning", "midday", "evening"][index]
                let plain = Array(Self.parts(day.page, look).prefix(3))
                for (grain, page) in stone(plain) {
                    let place = "the \(name) page, \(grain) stone"
                    check(Palette.ink, on: page, "ink on \(place)")
                    check(day.skyQuiet, on: page, "quiet on \(place)")
                    // The plate hides the stone (`colouredOnPage`).
                    check(Palette.link, on: flat(Palette.pill, over: plain), "link on its plate on the \(name) page")
                    check(Palette.ink, on: flat(Palette.ghost, over: page), "outlined button on \(place)")
                    check(Palette.warning, on: flat(Palette.warningFill, over: page), "warning on \(place)")
                    // A box hides the stone under it, or the stone would show through its words.
                    let box = flat(day.box, over: page)
                    check(Palette.ink, on: box, "ink in a box on \(place)")
                    check(day.quiet, on: box, "quiet in a box on \(place)")
                    check(Palette.link, on: flat(Palette.pill, over: box), "link on its plate in a box on \(place)")
                    check(Palette.cautionText, on: flat(Palette.cautionFill, over: box), "caution in a box on \(place)")
                }
                // The glow at its strongest, at the top of Eat and Today (and of every page in the morning). It was not
                // checked before DR-41. Ink: 4.5 to 1. Quiet words: 3 to 1 on its worst point, 4.5 with no mark there.
                for (grain, glow) in stone(flat(day.glow, over: plain)) {
                    check(Palette.ink, on: glow, "ink on the \(name) glow, \(grain) stone")
                    check(day.skyQuiet, on: glow, least: grain == "plain" ? 4.5 : 3, "quiet on the \(name) glow, \(grain) stone")
                }
            }
            check(Palette.onAction, on: Array(Self.parts(Palette.action, look).prefix(3)), "filled button")
            for tile in [TileColour.type, TileColour.scan, TileColour.fridge] {
                check(.white, on: Array(Self.parts(tile, look).prefix(3)), "white on a tile")
            }
        }
    }

    /// DR-41: the stone is plain to see, and it is not loud: each tile's deepest mark is in its range, and a tile holds
    /// only black and white.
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

/// DR-42, DR-43: the ingredients beside a title and the plate on Eat's card. They show only when their pictures are in
/// the app, so these tests hold before the pictures are made and after.
@MainActor
struct WorktopPictureTests {
    @Test func dr42_theIngredientsFollowTheTimeOfDay() throws {
        func part(_ hour: Int) throws -> DayPart {
            .at(try #require(london.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: hour))), calendar: london)
        }
        #expect(try part(3) == .evening)
        #expect(try part(4) == .morning)
        #expect(try part(10) == .morning)
        #expect(try part(11) == .midday)
        #expect(try part(16) == .midday)
        #expect(try part(17) == .evening)
        for part in DayPart.allCases {
            let names = try #require(Strewn.names[part])
            #expect(names.count >= 5)
            #expect(Set(names).count == names.count)
        }
        // No ingredient is in two times of day.
        #expect(Set(Strewn.names.values.joined()).count == Strewn.names.values.joined().count)
    }

    @Test func dr42_noPictureNoIngredient() {
        #expect(Strewn.pick(.midday, page: "Eat now", count: 3, has: { _ in false }).isEmpty)
        // Only the pictures that exist are picked, and a page always has the same ones.
        let two = Strewn.pick(.midday, page: "Eat now", count: 3, has: { ["strewn-lemon", "strewn-basil"].contains($0) })
        #expect(Set(two) == ["strewn-lemon", "strewn-basil"])
        #expect(two == Strewn.pick(.midday, page: "Eat now", count: 3, has: { ["strewn-lemon", "strewn-basil"].contains($0) }))
        let all = Strewn.pick(.evening, page: "Plan", count: 5, has: { _ in true })
        #expect(all.count == 5 && Set(all).count == 5)
        #expect(all.allSatisfy { $0.hasPrefix("strewn-") })
        // Two pages do not start at the same one.
        #expect(Strewn.pick(.evening, page: "Plan", count: 1, has: { _ in true })
            != Strewn.pick(.evening, page: "Today", count: 1, has: { _ in true }))
        // A name that is not a picture in the app.
        #expect(!Strewn.has("strewn-made-up-name"))
    }

    @Test func dr42_theIngredientsStayInTheirRow() {
        #expect(Strewn.counts == [5, 3, 1])
        for count in Strewn.counts {
            let spots = Strewn.spots(count)
            #expect(spots.count == count)
            for spot in spots {
                #expect(spot.x >= 0)
                // The last one can hang over the page's edge, by less than half of itself.
                #expect(spot.x + spot.size / 2 <= Strewn.width(count) + 16)
                // Not far above the title, not far under the first box.
                #expect(spot.y >= -PageTitle.topSpace && spot.y + spot.size <= 80)
            }
        }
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
