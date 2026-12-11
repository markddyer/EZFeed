import EZFeedRules
import SwiftUI
import Testing
import UIKit
@testable import EZFeedDev

/// DR-31: each tab has its own strong colour, every screen takes its colours from there, and all words can be read.
@MainActor
struct PlaceTests {
    @Test func dr31_everyTabHasItsOwnColour() {
        for look in [UIUserInterfaceStyle.light, .dark] {
            let tops = Place.allCases.map { Self.parts($0.colours.top, look).map { Int($0 * 255) } }
            #expect(Set(tops).count == Place.allCases.count)
        }
    }

    @Test func dr19_theMorningLightIsOnlyOnEatAndGoesBeforeTheEvening() throws {
        #expect(PlaceColours.sunlight(at: at("2026-12-08T03:30"), calendar: london) == 0)
        #expect(PlaceColours.sunlight(at: at("2026-12-08T08:30"), calendar: london) == 1)
        #expect(PlaceColours.sunlight(at: at("2026-12-08T16:30"), calendar: london) == 0.5)
        #expect(PlaceColours.sunlight(at: at("2026-12-08T18:00"), calendar: london) == 0)
        #expect(Place.allCases.allSatisfy { $0.colours.sun == 0 })
    }

    /// Words 4.5 to 1 or better, on every tab, light and dark: on the page at its brightest and its deepest, in a box,
    /// and on every filled part.
    @Test func dr31_allWordsCanBeRead() {
        for look in [UIUserInterfaceStyle.light, .dark] {
            func check(_ words: Color, on back: [CGFloat], least: Double = 4.5, _ name: String) {
                let value = Self.contrast(Self.over(Self.parts(words, look), back), back)
                #expect(value >= least, "\(look == .dark ? "dark" : "light") \(name): \(value)")
            }
            func flat(_ colour: Color, over back: [CGFloat]) -> [CGFloat] { Self.over(Self.parts(colour, look), back) }

            for place in Place.allCases {
                for (part, colour) in [("top", place.colours.top), ("page", place.colours.page)] {
                    let page = Array(Self.parts(colour, look).prefix(3)), name = "\(place) \(part)"
                    let box = flat(Palette.surface, over: page)
                    check(Palette.ink, on: page, "ink on \(name)")
                    check(Palette.secondary, on: page, "quiet on \(name)")
                    check(Palette.ink, on: box, "ink in a box on \(name)")
                    check(Palette.secondary, on: box, "quiet in a box on \(name)")
                    check(Palette.link, on: flat(Palette.pill, over: box), "link on its plate in a box on \(name)")
                    check(Palette.link, on: flat(Palette.pill, over: page), "link on its plate on \(name)")
                    check(Palette.ink, on: flat(Palette.ghost, over: box), "outlined button on \(name)")
                    check(Palette.warning, on: flat(Palette.warningFill, over: page), "warning on \(name)")
                    check(Palette.cautionText, on: flat(Palette.cautionFill, over: box), "caution on \(name)")
                }
            }
            check(Palette.onAction, on: Array(Self.parts(Palette.action, look).prefix(3)), "filled button")
            for tile in [TileColour.type, TileColour.scan, TileColour.fridge] {
                check(.white, on: Array(Self.parts(tile, look).prefix(3)), "white on a tile")
            }
        }
    }

    /// Owner, 11 December 2026: "only the Today screen updated with the new colours". So no screen names the page, box
    /// or quiet text colour itself, and none puts the action or a warning colour on words straight on the page.
    @Test func dr19_noScreenNamesItsOwnPageOrBoxColour() throws {
        let app = projectRoot.appending(path: "App")
        let files = try #require(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" && !["Design", "Dev"].contains($0.deletingLastPathComponent().lastPathComponent) }
        #expect(files.count > 40)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for old in ["Palette.surface", "foregroundStyle(Palette.secondary", "foregroundStyle(Palette.action)"] {
                #expect(!text.contains(old), "\(file.lastPathComponent): \(old)")
            }
        }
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
