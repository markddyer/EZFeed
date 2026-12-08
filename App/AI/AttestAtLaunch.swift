import ClaudeForFoundationModels
import Foundation
import os

/// E53: starts App Attest in the background at launch, so the first AI job does not wait 4 to 8
/// seconds for it. The package's attest is safe to run again and does nothing once done, so a
/// launch with no signal simply tries again next time. Phones only: the simulator has no Secure
/// Enclave and uses the development key instead.
enum AttestAtLaunch {
    private static let log = Logger(subsystem: "EZFeed", category: "ai")

    static func startIfNeeded(launch: AppLaunch) {
        #if targetEnvironment(simulator)
        return
        #else
        guard !launch.isSample else { return }
        guard let clientID = Bundle.main.object(forInfoDictionaryKey: "ClaudeClientID") as? String,
              clientID.hasPrefix("clid_") else {
            log.error("ai: no App Attest client ID (AI_ATTEST). fix: set CLAUDE_CLIENT_ID in Config/Local.xcconfig")
            return
        }
        Task.detached(priority: .utility) {
            let model = ClaudeLanguageModel(name: AIModels.quick, auth: .appAttest(clientID: clientID))
            do {
                try await model.authenticateIfNeeded()
                log.info("ai: attest ok")
            } catch {
                log.error("ai: attest failed (AI_ATTEST): \(String(describing: error), privacy: .public)")
            }
        }
        #endif
    }
}
