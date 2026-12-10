import ClaudeForFoundationModels
import EZFeedAI
import EZFeedRules
import Foundation
import FoundationModels
import os

/// What the gateway sends: one item only (N10). Photos travel as JPEG data, already resized (N11: 1,200 px).
enum AISend: Sendable {
    case label(LabelPhotoRequest, photos: [Data])
    case typedWords(TypedWordsRequest)
    /// N2's second half, for a typed meal (and the kitchen list) or for a fridge photo.
    case foodPick(FoodPickRequest, job: AIJob = .mealPick)
    case packetMatch(PacketMatchRequest)
    /// Part 6: the recipe check, with ingredient matching (N2).
    case recipeCheck(RecipeCheckRequest)
    /// E10: a page with no `Recipe` data: foods and grams for the copied lines.
    case linePick(LinePickRequest)
    /// Part 7: "Ideas from my fridge".
    case fridge(FridgePhotoRequest, photo: Data)

    var job: AIJob {
        switch self {
        case .label: .labelPhoto
        case .typedWords: .typedMeal
        case .foodPick(_, let job): job
        case .packetMatch: .packetMatch
        case .recipeCheck: .recipeCheck
        case .linePick: .recipeMatch
        case .fridge: .fridgePhoto
        }
    }

    /// The most tokens an answer may use (CEO-8 (1): a longer answer is cut off and fails, never billed further).
    var maximumResponseTokens: Int {
        switch self {
        case .label, .fridge: 1_500
        case .typedWords, .foodPick: 2_000
        case .packetMatch: 200
        case .recipeCheck: 5_000
        case .linePick: 3_000
        }
    }

    /// The instructions and prompt sent, for the accuracy test's spending limit (DX14).
    var text: (instructions: String, prompt: String) {
        switch self {
        case .label(let label, _): (LabelPhotoRequest.instructions, label.prompt)
        case .typedWords(let words): (TypedWordsRequest.instructions, words.prompt)
        case .foodPick(let pick, _): (FoodPickRequest.instructions, pick.prompt)
        case .packetMatch(let match): (PacketMatchRequest.instructions, match.prompt)
        case .recipeCheck(let check): (RecipeCheckRequest.instructions, check.prompt)
        case .linePick(let pick): (LinePickRequest.instructions, pick.prompt)
        case .fridge(let fridge, _): (FridgePhotoRequest.instructions, fridge.prompt)
        }
    }
}

/// The model's answer in its raw shape (E47): only `EZFeedAI`'s checks read it.
enum AIReply: Sendable, Equatable {
    case label(LabelAnswer)
    case typedItems(TypedItemsAnswer)
    case foodPick(FoodPickAnswer)
    case packetMatch(PacketMatchAnswer)
    case recipeCheck(RecipeCheckAnswer)
    case linePick(LinePickAnswer)
    case fridge(FridgeAnswer)
}

struct AIExchange: Sendable {
    var reply: AIReply
    var tokensIn: Int
    var tokensOut: Int
    var model: String
}

/// The one thing that reaches Claude: `ClaudeTransport` on the phone and in the simulator, a recorded transport in
/// tests and in EZFeedDev's `-aiRecorded` mode.
protocol AITransport: Sendable {
    func send(_ request: AISend) async throws -> AIExchange
}

/// ENG-T10: the only caller of Anthropic's package. It adds the busy waits (E12), the error codes (N12, DX11) and the
/// AI job log (DR-28), and runs CEO-8's checks before anything sees an answer. Sample mode has no transport, so it
/// never calls AI.
@MainActor final class AIGateway {
    private let transport: (any AITransport)?
    let log: AIJobLog
    private let now: @Sendable () -> Date
    private let sleep: @Sendable (TimeInterval) async throws -> Void
    private let calendar: Calendar
    private let logger = Logger(subsystem: "EZFeed", category: "ai")

    init(transport: (any AITransport)?, log: AIJobLog, calendar: Calendar = .current,
         now: @escaping @Sendable () -> Date = { Date() },
         sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }) {
        self.transport = transport
        self.log = log
        self.calendar = calendar
        self.now = now
        self.sleep = sleep
    }

    var canCallAI: Bool { transport != nil }

    /// Sends one request and checks its answer. A busy answer waits 30 seconds, 2 minutes, then 10 minutes (E12);
    /// any other failure returns at once with its code, for the job's N12 row. A job N12 never retries (the fridge
    /// photo: the owner is looking at the screen) does not wait either.
    func run<Checked>(_ request: AISend,
                      check: (AIReply) -> Result<Checked, AICheckFailure>) async -> Result<Checked, AIFailure> {
        let job = request.job
        guard let transport else {
            return .failure(AIFailure(code: .noSignal))
        }
        var retry = 0
        while true {
            do {
                let exchange = try await transport.send(request)
                switch check(exchange.reply) {
                case .success(let checked):
                    record(AIJobLogEntry(job: job, model: exchange.model, tokensIn: exchange.tokensIn,
                                         tokensOut: exchange.tokensOut, at: now()))
                    return .success(checked)
                case .failure(let problem):
                    let failure = AIFailure(code: problem.code, reason: problem.reason)
                    record(AIJobLogEntry(job: job, model: exchange.model, tokensIn: exchange.tokensIn,
                                         tokensOut: exchange.tokensOut, failure: failure, at: now()))
                    return .failure(failure)
                }
            } catch {
                let (kind, text) = AIErrorMapping.kind(of: error)
                let failure = AIFailure.classify(kind: kind, text: text, now: now(), calendar: calendar)
                let model = AIModels.model(for: job.tier).id
                if failure.code == .busy, job.retry != .never, let wait = BusyWaits.wait(beforeRetry: retry + 1) {
                    retry += 1
                    let next = now().addingTimeInterval(wait)
                    record(AIJobLogEntry(job: job, model: model, failure: failure, at: now(), tryNumber: retry,
                                         tryLimit: BusyWaits.waits.count, nextTry: next))
                    do {
                        try await sleep(wait)
                    } catch {
                        return .failure(failure)
                    }
                    continue
                }
                record(AIJobLogEntry(job: job, model: model, failure: failure, at: now(), tryNumber: retry,
                                     tryLimit: retry > 0 ? BusyWaits.waits.count : 0))
                return .failure(failure)
            }
        }
    }

    private func record(_ entry: AIJobLogEntry) {
        log.append(entry)
        let line = entry.line(calendar: calendar)
        if entry.failure == nil {
            logger.info("\(line, privacy: .public)")
        } else {
            logger.error("\(line, privacy: .public)")
        }
        DevLog.ai(line)
    }
}

/// N12, DX11: the package's errors in plain terms. The package passes API errors on as they are, with the error type
/// and request ID in their text; 429 and 529 both arrive as `rateLimited`.
enum AIErrorMapping {
    static func kind(of error: any Error) -> (AIErrorKind, String) {
        if let claude = error as? ClaudeError {
            switch claude {
            case .missingCredential: return (.missingCredential, claude.localizedDescription)
            case .attestationUnsupported: return (.attestUnsupported, claude.localizedDescription)
            case .attestationFailed: return (.attestFailed, claude.localizedDescription)
            @unknown default: return (.other, claude.localizedDescription)
            }
        }
        if let model = error as? LanguageModelError {
            switch model {
            case .rateLimited(let detail): return (.rateLimited, detail.debugDescription)
            case .timeout(let detail): return (.timeout, detail.debugDescription)
            case .refusal, .guardrailViolation: return (.refused, "refused")
            case .contextSizeExceeded: return (.cutOff, "context size exceeded")
            default: return (.unreadable, String(describing: model))
            }
        }
        // iOS 27: an answer that does not fit the requested shape (was GenerationError.decodingFailure).
        if error is GeneratedContent.ParsingError { return (.unreadable, "parsing failure") }
        if let url = error as? URLError {
            return (url.code == .timedOut ? .timeout : .noSignal, url.localizedDescription)
        }
        if error is DecodingError { return (.unreadable, "decoding failure") }
        return (.other, (error as? LocalizedError)?.errorDescription ?? String(describing: error))
    }
}
