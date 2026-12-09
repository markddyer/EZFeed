import EZFeedAI
import EZFeedRules
import Foundation
import Synchronization
import Testing
@testable import EZFeedDev

// ENG-T20, DX-T7: the recipe accuracy test. It costs money, so it runs only through `tools/eval/run.sh`, which needs
// the owner's single-use yes and passes a dollar cap. A plain test run skips it. The cap test below costs nothing.

/// DX14: a dollar cap checked before each request against that request's worst-case cost. A request that could
/// pass the cap is never sent; the run stops and says why.
final class CappedTransport: AITransport, Sendable {
    struct Stopped: Error, Sendable {
        let line: String
    }

    /// A safe upper bound on tokens: never fewer than one per 2 characters, plus the request's fixed parts (its
    /// answer shape and the package's wrapping).
    static let charactersPerToken = 2.0
    static let fixedTokens = 2_000

    let base: any AITransport
    let cap: Double
    private let state = Mutex<(spent: Double, sent: Int, stopped: String?)>((0, 0, nil))
    /// Every request sent and its raw answer, for reading a failure after a paid run (results stay in `Private/`).
    private let record = Mutex<[EvalExchange]>([])

    init(base: any AITransport, cap: Double) {
        self.base = base
        self.cap = cap
    }

    var spent: Double { state.withLock { $0.spent } }
    var sent: Int { state.withLock { $0.sent } }
    var stopped: String? { state.withLock { $0.stopped } }
    var exchanges: [EvalExchange] { record.withLock { $0 } }

    static func worstCase(_ request: AISend) -> Double {
        let text = request.text
        let input = Int((Double(text.instructions.count + text.prompt.count) / charactersPerToken).rounded(.up))
            + fixedTokens
        return request.job.tier.cost(tokensIn: input, tokensOut: request.maximumResponseTokens)
    }

    func send(_ request: AISend) async throws -> AIExchange {
        let worst = Self.worstCase(request)
        try state.withLock { state in
            if let stopped = state.stopped { throw Stopped(line: stopped) }
            guard state.spent + worst <= cap else {
                let line = "EVAL_CAP: stopped before a request: spent US$\(Self.money(state.spent)), next request could "
                    + "cost up to US$\(Self.money(worst)), cap US$\(Self.money(cap))."
                state.stopped = line
                throw Stopped(line: line)
            }
            state.sent += 1
        }
        var entry = EvalExchange(request)
        do {
            let exchange = try await base.send(request)
            let cost = request.job.tier.cost(tokensIn: exchange.tokensIn, tokensOut: exchange.tokensOut)
            state.withLock { $0.spent += cost }
            entry.answer = EvalExchange.json(exchange.reply)
            record.withLock { $0.append(entry) }
            return exchange
        } catch {
            entry.error = String(describing: type(of: error))
            record.withLock { $0.append(entry) }
            throw error
        }
    }

    static func money(_ dollars: Double) -> String { String(format: "%.3f", dollars) }
}

/// One request of a paid run: each line with its short list, and the answer as the model gave it.
struct EvalExchange: Encodable, Sendable {
    struct Line: Encodable, Sendable {
        let number: Int
        let text: String
        let phoneGrams: Double?
        let choices: [String]
    }

    let job: String
    let lines: [Line]
    var answer: String?
    var error: String?

    init(_ request: AISend) {
        job = request.job.words
        let lines: [RecipeCheckRequest.Line] = switch request {
        case .recipeCheck(let check): check.lines
        case .linePick(let pick): pick.lines
        default: []
        }
        self.lines = lines.enumerated().map { number, line in
            Line(number: number, text: line.text, phoneGrams: line.phoneGrams,
                 choices: line.choices.map { "\($0.id): \($0.name)" })
        }
    }

    static func json(_ reply: AIReply) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data: Data? = switch reply {
        case .recipeCheck(let answer): try? encoder.encode(answer)
        case .linePick(let answer): try? encoder.encode(answer)
        default: nil
        }
        return data.flatMap { String(data: $0, encoding: .utf8) }
    }
}

/// What `tools/eval/run.sh` passes in (through `TEST_RUNNER_` settings).
struct EvalSettings {
    let folder: URL
    let cap: Double
    let output: URL
    let revision: String
    let inputs: String

    static let current: EvalSettings? = {
        let environment = ProcessInfo.processInfo.environment
        guard let folder = environment["EZFEED_EVAL_DIR"], let capText = environment["EZFEED_EVAL_CAP"],
              let cap = Double(capText), cap > 0, let output = environment["EZFEED_EVAL_OUT"] else { return nil }
        return EvalSettings(folder: URL(filePath: folder), cap: cap, output: URL(filePath: output),
                            revision: environment["EZFEED_EVAL_REVISION"] ?? "unknown",
                            inputs: environment["EZFEED_EVAL_INPUTS"] ?? "unknown")
    }()
}

/// `Private/eval/list.json`: the saved pages, and for the 3 hand-worked dishes their per-serving values (E11).
struct EvalList: Decodable {
    struct Item: Decodable {
        let file: String
        let link: String
        let handWorked: [String: Double]?
        /// Owner's choice B (9 Dec 2026): a page figure its own ingredient list cannot give, with the reason. It
        /// is still compared and shown, but does not fail the run.
        let pageDiffers: [String: String]?
    }

    let recipes: [Item]
}

/// One recipe's result, written for the owner to read (every line and step against the page; every fix real).
struct EvalResult: Encodable {
    struct Line: Encodable {
        let text: String
        let food: String?
        let grams: Double?
        let negligible: Bool
        let unclear: Bool
        let reason: String
    }

    struct Compared: Encodable {
        let nutrient: String
        let app: Double?
        let other: Double?
        let margin: Double
        let within: Bool?
        /// Why the page's figure is known to differ (owner's choice B); nil for every other figure.
        var pageDiffers: String?
    }

    let link: String
    var outcome: String
    var name = ""
    var servings = 0.0
    var state = ""
    var verdict = ""
    var lines: [Line] = []
    var method: [String] = []
    var fixes: [String] = []
    var againstPage: [Compared] = []
    var againstHandWorked: [Compared] = []
    /// The `ai:` job log lines for this recipe (a refused answer says why, DX11).
    var log: [String] = []
    var exchanges: [EvalExchange] = []
}

struct EvalReport: Encodable {
    let revision: String
    let inputs: String
    let models: [String]
    let cap: Double
    var spent = 0.0
    var requests = 0
    var stopped: String?
    var results: [EvalResult] = []
    /// Success criteria: calories and protein within 15% of the page where it gives them; the hand-worked dishes
    /// within 15% (energy, protein, salt, fibre) and 25% (iron, vitamin C).
    var figuresPass = false
}

@MainActor
struct RecipeEvalTests {
    /// DX-T7: with a cap below one request's worst-case cost, nothing is sent and the run says why.
    @Test func dx14_aCapBelowOneRequestSendsNothing() async throws {
        let inner = ScriptedTransport([])
        let capped = CappedTransport(base: inner, cap: 0.01)
        let model = AppModel(launch: AppLaunch(sample: .empty, screen: .today, clock: at("2026-12-08T18:30")),
                             calendar: london, transport: capped)
        await model.start()
        let outcome = await model.copyRecipe(link: RecipeFlowTests.link, page: RecipeFlowTests.page)
        guard case .copied(let record) = outcome else {
            Issue.record("expected a copy waiting for its check")
            return
        }
        #expect(record.state == .notChecked)
        #expect(await inner.calls == 0)
        #expect(capped.sent == 0)
        #expect(capped.stopped?.hasPrefix("EVAL_CAP: stopped before a request") == true)
        #expect(CappedTransport.worstCase(.recipeCheck(RecipeCheckRequest(
            recipeData: "", pageText: String(repeating: "a", count: 24_000), cutShort: false, lines: [])))
            > 0.05)
    }

    @Test func dx14_spendingIsCountedAndTheCapHolds() async throws {
        let answer = RecordedTransport()
        let capped = CappedTransport(base: Priced(answer), cap: 1)
        let model = AppModel(launch: AppLaunch(sample: .empty, screen: .today, clock: at("2026-12-08T18:30")),
                             calendar: london, transport: capped)
        await model.start()
        _ = await model.copyRecipe(link: RecipeFlowTests.link, page: RecipeFlowTests.page)
        #expect(capped.sent == 1)
        // 10,000 tokens in and 2,000 out on the careful tier: US$0.02 + US$0.02.
        #expect(abs(capped.spent - 0.04) < 0.000_1)
        // The run keeps each request's lines with their short lists, and the raw answer, for reading a failure.
        let exchange = try #require(capped.exchanges.first)
        #expect(exchange.job == "recipe check")
        #expect(!exchange.lines.isEmpty)
        #expect(exchange.answer?.contains("\"lines\"") == true)
    }

    /// ENG-T20: the paid run. Skipped unless `tools/eval/run.sh` started it with the owner's yes.
    @Test(.enabled(if: EvalSettings.current != nil), .timeLimit(.minutes(30)))
    func eng_t20_recipeAccuracy() async throws {
        let settings = try #require(EvalSettings.current)
        let list = try JSONDecoder().decode(EvalList.self,
                                            from: Data(contentsOf: settings.folder.appending(path: "list.json")))
        let capped = CappedTransport(base: ClaudeTransport.current(), cap: settings.cap)
        let model = AppModel(launch: AppLaunch(sample: .empty, screen: .today, clock: Date()), calendar: london,
                             transport: capped)
        await model.start()
        var report = EvalReport(revision: settings.revision, inputs: settings.inputs,
                                models: [AIModels.careful.id, AIModels.quick.id], cap: settings.cap)
        var pass = true
        for item in list.recipes {
            guard capped.stopped == nil else { break }
            let html = try String(contentsOf: settings.folder.appending(path: item.file), encoding: .utf8)
            var result = EvalResult(link: item.link, outcome: "")
            let sentBefore = capped.exchanges.count
            let loggedBefore = model.gateway.log.entries.count
            defer {
                result.exchanges = Array(capped.exchanges.dropFirst(sentBefore))
                result.log = model.gateway.log.entries.dropFirst(loggedBefore).map { $0.line(calendar: london) }
                report.results.append(result)
            }
            switch await model.copyRecipe(link: item.link, page: html) {
            case .failed(let problem):
                result.outcome = "failed: \(problem)"
                pass = false
            case .existing:
                result.outcome = "same link twice in the list"
                pass = false
            case .copied(let record):
                // N12: the app tries a check that did not finish again by itself, up to 3 times (fourth accuracy
                // test: one answer skipped every line). The test does the same and says how many tries it took.
                for _ in 0..<2 where record.state != .checked { await model.retryWaitingRecipes() }
                result.outcome = record.checkTries > 1 ? "copied after \(record.checkTries) tries" : "copied"
                Self.describe(record, model: model, into: &result)
                let worked = model.totals(record).perServing(max(record.servings, 1))
                let page = record.correctedPageFigures.perServing
                for nutrient in [Nutrient.energyKcal, .proteinG] {
                    var compared = Self.compare(nutrient, app: worked[nutrient], other: page[nutrient], margin: 0.15)
                    compared.pageDiffers = item.pageDiffers?[nutrient.rawValue]
                    result.againstPage.append(compared)
                    if compared.within == false, compared.pageDiffers == nil { pass = false }
                }
                for (key, value) in (item.handWorked ?? [:]).sorted(by: { $0.key < $1.key }) {
                    guard let nutrient = Nutrient(rawValue: key) else { continue }
                    let margin = nutrient == .ironMg || nutrient == .vitaminCMg ? 0.25 : 0.15
                    let compared = Self.compare(nutrient, app: worked[nutrient], other: value, margin: margin)
                    result.againstHandWorked.append(compared)
                    if compared.within != true { pass = false }
                }
                if record.state != .checked { pass = false }
            }
        }
        report.spent = capped.spent
        report.requests = capped.sent
        report.stopped = capped.stopped
        report.figuresPass = pass && capped.stopped == nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(report).write(to: settings.output)
        #expect(capped.stopped == nil, "\(capped.stopped ?? "")")
        #expect(report.figuresPass)
    }

    static func describe(_ record: RecipeRecord, model: AppModel, into result: inout EvalResult) {
        result.name = record.name
        result.servings = record.servings
        result.state = record.state.rawValue
        result.verdict = record.verdictGood ? "good" : "not good: \(record.verdictReason)"
        result.method = record.method
        result.lines = record.lines.map { line in
            EvalResult.Line(text: line.text, food: line.foodID.flatMap { model.food(choiceID: $0)?.name },
                            grams: line.grams, negligible: line.negligible, unclear: line.unclear,
                            reason: line.reason)
        }
        result.fixes = record.fixes.map { "\($0.kind.rawValue): \($0.before) -> \($0.after) (\($0.reason))" }
    }

    static func compare(_ nutrient: Nutrient, app: Double?, other: Double?, margin: Double) -> EvalResult.Compared {
        let within: Bool? = if let app, let other {
            other == 0 ? app == 0 : abs(app - other) / other <= margin
        } else {
            nil
        }
        return EvalResult.Compared(nutrient: nutrient.rawValue, app: app, other: other, margin: margin, within: within)
    }
}

/// Recorded answers with a fixed token count, for the cap's sums.
struct Priced: AITransport {
    let base: any AITransport

    init(_ base: any AITransport) {
        self.base = base
    }

    func send(_ request: AISend) async throws -> AIExchange {
        let exchange = try await base.send(request)
        return AIExchange(reply: exchange.reply, tokensIn: 10_000, tokensOut: 2_000, model: exchange.model)
    }
}
