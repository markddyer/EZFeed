// swift-tools-version: 6.2
import PackageDescription

// EZFeedCore depends on Foundation only, so `swift test` runs on Linux as well as macOS (ENG-T3).
//
// EZFeedRules holds the food rules (targets, limits, the Planner, "What do I eat now?", leftovers,
// the CoFID table). EZFeedAI holds the AI request shapes (N10's allowed fields only) and the
// answer checks (CEO-8). EZFeedAI may use EZFeedRules; EZFeedRules can never use EZFeedAI, so the
// build fails if rule code reaches for AI code (E51). Only what the screens need is public.
let package = Package(
    name: "EZFeedCore",
    platforms: [
        .iOS("27.1"),
        .macOS("15.0"),
    ],
    products: [
        .library(name: "EZFeedRules", targets: ["EZFeedRules"]),
        .library(name: "EZFeedAI", targets: ["EZFeedAI"]),
    ],
    targets: [
        // The UK food table (E46), made by tools/make-cofid.swift. Open Government Licence v3.0. Foods it lacks
        // come from USDA FoodData Central (public domain), made by tools/make-extra-foods.py, and from the
        // Australian Food Composition Database (FSANZ licence, based on CC BY-SA 3.0 AU; its terms are in the
        // file), made by tools/make-afcd-foods.py.
        .target(name: "EZFeedRules", resources: [.copy("CoFID/cofid-2021.json"), .copy("CoFID/extra-foods.json"),
                                                 .copy("CoFID/afcd-foods.json")]),
        .target(name: "EZFeedAI", dependencies: ["EZFeedRules"]),
        .testTarget(name: "EZFeedRulesTests", dependencies: ["EZFeedRules"]),
        .testTarget(name: "EZFeedAITests", dependencies: ["EZFeedAI", "EZFeedRules"]),
    ]
)
