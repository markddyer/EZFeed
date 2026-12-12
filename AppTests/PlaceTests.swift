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
    @Test func dr19_allWordsCanBeRead() {
        for look in [UIUserInterfaceStyle.light, .dark] {
            func check(_ words: Color, on back: [CGFloat], least: Double = 4.5, _ name: String) {
                let value = Self.contrast(Self.over(Self.parts(words, look), back), back)
                #expect(value >= least, "\(look == .dark ? "dark" : "light") \(name): \(value)")
            }
            func flat(_ colour: Color, over back: [CGFloat]) -> [CGFloat] { Self.over(Self.parts(colour, look), back) }

            for (index, day) in DayColours.all.enumerated() {
                let name = ["morning", "midday", "evening"][index]
                let page = Array(Self.parts(day.page, look).prefix(3))
                let box = flat(day.box, over: page)
                check(Palette.ink, on: page, "ink on the \(name) page")
                check(day.skyQuiet, on: page, "quiet on the \(name) page")
                check(Palette.ink, on: box, "ink in a \(name) box")
                check(day.quiet, on: box, "quiet in a \(name) box")
                check(Palette.link, on: flat(Palette.pill, over: box), "link on its plate in a \(name) box")
                check(Palette.link, on: flat(Palette.pill, over: page), "link on its plate on the \(name) page")
                check(Palette.ink, on: flat(Palette.ghost, over: page), "outlined button on the \(name) page")
                check(Palette.warning, on: flat(Palette.warningFill, over: page), "warning on the \(name) page")
                check(Palette.cautionText, on: flat(Palette.cautionFill, over: box), "caution in a \(name) box")
            }
            check(Palette.onAction, on: Array(Self.parts(Palette.action, look).prefix(3)), "filled button")
            for tile in [TileColour.type, TileColour.scan, TileColour.fridge] {
                check(.white, on: Array(Self.parts(tile, look).prefix(3)), "white on a tile")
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
