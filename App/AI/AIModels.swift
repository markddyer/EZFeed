import ClaudeForFoundationModels
import EZFeedAI

/// The Claude models EZFeed uses, in one place (rule N11; CEO review Section 10). From build step 3
/// the AI gateway (ENG-T10) is their only user; a model change needs the accuracy test (DX13).
enum AIModels {
    /// Typed meals and packet matching (N11).
    static let quick: ClaudeModel = .haiku5_5
    /// Recipe checks, label and fridge photos, the weekly hunt (N11).
    static let careful: ClaudeModel = .sonnet5_5

    static func model(for tier: AITier) -> ClaudeModel {
        switch tier {
        case .quick: quick
        case .careful: careful
        }
    }
}
