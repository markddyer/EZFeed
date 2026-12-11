#if EZFEED_DEV
import EZFeedAI
import EZFeedRules
import Foundation

/// EZFeedDev's sample data for the weekly hunt: made-up ideas and a service that answers from here. Nothing leaves the
/// phone, the Keychain is never used, and nothing is billed.
enum RecordedHunt {
    /// The traybake has its page, for the preview; the others are like ideas saved before 11 December 2026.
    static let ideas = [
        traybake,
        HuntIdea(link: "https://example.com/recipes/made-up-red-lentil-dahl", name: "Made-up red lentil dahl",
                 reason: "One pot, freezes well"),
        HuntIdea(link: "https://example.com/recipes/made-up-lentil-soup", name: "Made-up red lentil soup",
                 reason: "One pot, 10 min"),
        HuntIdea(link: "https://example.com/recipes/made-up-baked-eggs", name: "Made-up baked eggs with peppers",
                 reason: "One pan, 8 min"),
        HuntIdea(link: "https://example.com/recipes/made-up-bean-chilli", name: "Made-up bean chilli",
                 reason: "One pot, tins only"),
    ]

    private static let traybake: HuntIdea = {
        var idea = HuntIdea(link: "https://example.com/recipes/made-up-chicken-traybake", name: "Made-up chicken traybake",
                            reason: "15 min, one tray")
        idea.page = PageRecipe(
            name: "Made-up chicken traybake", servings: 4,
            ingredients: ["8 chicken thighs, skin removed", "500 g new potatoes, halved", "2 red peppers, sliced",
                          "1 red onion, cut into wedges", "200 g cherry tomatoes", "2 tbsp olive oil",
                          "1 tsp smoked paprika"],
            method: ["Heat the oven to 200C (180C fan).", "Put everything on one large tray and mix well with the oil.",
                     "Cook for 45 minutes, until the chicken is cooked through. Turn it once."],
            prepMinutes: 15, cookMinutes: 45, nutrition: ["calories": "430 kcal"])
        return idea
    }()

    /// On, with last Sunday's ideas, in `-sampleData week`; off in the others.
    static func state(for launch: AppLaunch) -> HuntState {
        let on = launch.sample == .week
        var state = HuntState(key: MemoryHuntKey(on ? "sk-ant-sample" : nil), send: { _ in (Data("{\"data\":[]}".utf8), 200) },
                              page: { _ in .failure(.blocked) }, deployment: "depl_sample")
        if on { state.memory.turnedOnAt = .distantPast }
        return state
    }

    static func record(now: Date) -> HuntRecord {
        let record = HuntRecord()
        record.runID = "drun_sample"
        record.startedAt = HuntWeek.newest(now: now)
        record.ideas = ideas
        return record
    }
}
#endif
