import Foundation

/// The screens a launch can open on. `styles` is EZFeedDev's design-check page (Design T2).
enum AppScreen: String, CaseIterable, Sendable {
    case eat, today, plan, shopping, recipes, me, styles
    /// EZFeedDev only: Me > AI use with made-up AI use and a budget pause (Design T15's check).
    case aiUse
    /// EZFeedDev only: the first copied recipe (step 4; made-up recipes are in `-sampleData week`).
    case recipe

    /// The tab it is in (DR-31): Me opens from Today.
    var tab: Place {
        switch self {
        case .eat, .styles: .eat
        case .today, .me, .aiUse: .today
        case .plan: .plan
        case .shopping: .shopping
        case .recipes, .recipe: .recipes
        }
    }
}

/// What this launch asks for. EZFeed always opens the real app on Eat. Only EZFeedDev reads
/// the sample flags (DX5), so the real build ignores them: the parsing code is not in it.
struct AppLaunch: Sendable, Equatable {
    /// Made-up data instead of the real store; nil in the real app.
    var sample: SampleData?
    var screen: AppScreen
    /// A fixed time for screenshots and tests (`-clock`); nil means the real time.
    var clock: Date?

    var isSample: Bool { sample != nil }

    static let real = AppLaunch(sample: nil, screen: .eat, clock: nil)

    static let current: AppLaunch = {
        #if EZFEED_DEV
        switch SampleLaunch.parse(ProcessInfo.processInfo.arguments) {
        case .success(let launch?):
            return launch
        case .success(nil):
            return .real
        case .failure(let problem):
            // One line an agent can act on; the app then opens normally.
            SampleLaunch.say(problem.line)
            return .real
        }
        #else
        return .real
        #endif
    }()
}

/// The made-up data sets (DX5). Filled with foods and meals from build step 2.
enum SampleData: String, CaseIterable, Sendable {
    /// `kitchen`: a made-up profile with no foods, on the first run's kitchen step (DR-11).
    case day, week, empty, kitchen
}
