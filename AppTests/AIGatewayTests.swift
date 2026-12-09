import ClaudeForFoundationModels
import EZFeedAI
import EZFeedRules
import Foundation
import FoundationModels
import Synchronization
import Testing
@testable import EZFeedDev

/// A transport that plays back one scripted step per call. Errors are the package's own types (DX-T4: recorded package
/// errors, not hand-made mocks of fields the package never gives).
actor ScriptedTransport: AITransport {
    enum Step: Sendable {
        case answer(AIReply)
        case fail(any Error & Sendable)
    }

    private var steps: [Step]
    private(set) var calls = 0
    private(set) var sent: [AISend] = []

    init(_ steps: [Step]) {
        self.steps = steps
    }

    func send(_ request: AISend) async throws -> AIExchange {
        calls += 1
        sent.append(request)
        let step = steps.isEmpty ? .fail(URLError(.notConnectedToInternet)) : steps.removeFirst()
        switch step {
        case .answer(let reply):
            return AIExchange(reply: reply, tokensIn: 1_000, tokensOut: 100, model: "claude-haiku-5-5")
        case .fail(let error):
            throw error
        }
    }
}

/// An injected clock: `sleep` moves time on at once and remembers each wait.
final class TestClock: Sendable {
    private let state: Mutex<(now: Date, waits: [TimeInterval])>

    init(_ start: Date) {
        state = Mutex((start, []))
    }

    var now: Date { state.withLock { $0.now } }
    var waits: [TimeInterval] { state.withLock { $0.waits } }

    func sleep(_ seconds: TimeInterval) {
        state.withLock {
            $0.now = $0.now.addingTimeInterval(seconds)
            $0.waits.append(seconds)
        }
    }
}

/// The package's API error as it reaches the app: its text is "type: message (request_id: req_...)" (the type itself
/// is internal to the package, so only its text can be recorded).
struct RecordedAPIError: LocalizedError, Sendable {
    let errorDescription: String?
}

/// 529 as the package passes it on (DX11: 429 and 529 both arrive as `rateLimited`, no status).
let recordedOverloaded = LanguageModelError.rateLimited(
    .init(resetDate: nil, debugDescription: "Overloaded (request_id: req_011CXoverloaded)"))

@MainActor
struct AIGatewayTests {
    let clock = TestClock(at("2026-12-08T12:30"))

    func gateway(_ transport: ScriptedTransport?) -> AIGateway {
        let clock = clock
        return AIGateway(transport: transport, log: AIJobLog(file: nil), calendar: london, now: { clock.now },
                         sleep: { clock.sleep($0) })
    }

    let match = PacketMatchRequest(productName: "Made-up Oat Bar", foodType: "Cereal bars",
                                   choices: [AIChoice(id: "cofid:11-1", name: "Cereal bars")])

    func runMatch(_ gateway: AIGateway) async -> Result<String?, AIFailure> {
        await gateway.run(.packetMatch(match)) { (reply: AIReply) -> Result<String?, AICheckFailure> in
            guard case .packetMatch(let answer) = reply else { return .failure(AICheckFailure(.badAnswer, "shape")) }
            return PacketMatchCheck.check(answer, request: match, end: .complete)
        }
    }

    @Test func e12_busyWaitsThirtySecondsTwoMinutesTenMinutesThenFails() async {
        let transport = ScriptedTransport(Array(repeating: .fail(recordedOverloaded), count: 4))
        let gateway = gateway(transport)
        let result = await runMatch(gateway)
        #expect(result == .failure(AIFailure(code: .busy, requestID: "req_011CXoverloaded")))
        #expect(clock.waits == [30, 120, 600])
        #expect(await transport.calls == 4)
        #expect(gateway.log.entries.count == 4)
        #expect(gateway.log.entries.last?.nextTry == nil)
    }

    @Test func e12_busyThenAnswerSucceedsAfterOneWait() async {
        let transport = ScriptedTransport([.fail(recordedOverloaded),
                                           .answer(.packetMatch(PacketMatchAnswer(choiceID: "cofid:11-1")))])
        let gateway = gateway(transport)
        #expect(await runMatch(gateway) == .success("cofid:11-1"))
        #expect(clock.waits == [30])
        #expect(gateway.log.entries.map(\.failure?.code) == [.busy, nil])
        #expect(gateway.log.entries.last?.tokensIn == 1_000)
    }

    /// DX-T4: the recorded `rateLimited` error gives a line with AI_BUSY, "status not given", the request ID,
    /// "try 2 of 3" and the next try time.
    @Test func dxT4_busyLineHasCodeStatusRequestTryAndNextTry() async {
        let transport = ScriptedTransport([.fail(recordedOverloaded), .fail(recordedOverloaded),
                                           .answer(.packetMatch(PacketMatchAnswer(choiceID: "none")))])
        let gateway = gateway(transport)
        _ = await runMatch(gateway)
        let line = gateway.log.entries[1].line(calendar: london)
        #expect(line == "ai: packet match waits (AI_BUSY): status not given, request req_011CXoverloaded, try 2 of 3, "
            + "next try 12:32:30")
    }

    /// DX-T4: no key in the simulator.
    @Test func dxT4_missingCredentialIsNoDevKey() async {
        let gateway = gateway(ScriptedTransport([.fail(ClaudeError.missingCredential)]))
        let result = await runMatch(gateway)
        #expect(result == .failure(AIFailure(code: .noDevKey)))
        #expect(clock.waits.isEmpty)
    }

    /// N12: a budget error is not retried, and pauses AI until the date the API gives.
    @Test func n12_budgetErrorIsNotRetriedAndPausesAI() async {
        let text = "invalid_request_error: You have reached your specified workspace API usage limits. You will regain "
            + "access on 2027-01-01 at 00:00 UTC. (request_id: req_011CXbudget)"
        let gateway = gateway(ScriptedTransport([.fail(RecordedAPIError(errorDescription: text))]))
        guard case .failure(let failure) = await runMatch(gateway) else {
            Issue.record("expected a failure")
            return
        }
        #expect(failure.code == .budget)
        #expect(failure.status == 400)
        #expect(clock.waits.isEmpty)
        let summary = AIUseSummary(log: gateway.log.entries, now: clock.now, calendar: london)
        #expect(summary.pausedUntil == failure.pausedUntil)
    }

    /// N12: no signal fails at once, with no wait.
    @Test func n12_noSignalFailsAtOnce() async {
        let gateway = gateway(ScriptedTransport([.fail(URLError(.notConnectedToInternet))]))
        #expect(await runMatch(gateway) == .failure(AIFailure(code: .noSignal)))
        #expect(clock.waits.isEmpty)
    }

    /// CEO-8: an answer that fails its check is a failure with AI_CHECK_FAILED, and nothing reaches the caller.
    @Test func ceo8_anAnswerOffTheListFailsTheCheck() async {
        let gateway = gateway(ScriptedTransport([.answer(.packetMatch(PacketMatchAnswer(choiceID: "cofid:99-9")))]))
        guard case .failure(let failure) = await runMatch(gateway) else {
            Issue.record("expected a failure")
            return
        }
        #expect(failure.code == .checkFailed)
        #expect(gateway.log.entries.first?.tokensOut == 100)
    }

    /// Sample mode has no transport, so it never calls AI.
    @Test func dx5_noTransportNeverCallsAI() async {
        let gateway = gateway(nil)
        #expect(!gateway.canCallAI)
        #expect(await runMatch(gateway) == .failure(AIFailure(code: .noSignal)))
        #expect(gateway.log.entries.isEmpty)
    }

    /// DX-T4: words planted in the request and echoed back in an error text never reach a log line.
    @Test func dxT4_plantedWordsNeverReachALogLine() async {
        let marker = "ZQXMARKER"
        let words = TypedWordsRequest(words: "\(marker) toast and \(marker) beans")
        let echo = "invalid_request_error: could not read \(marker) toast (request_id: req_011CXecho)"
        let gateway = gateway(ScriptedTransport([.fail(RecordedAPIError(errorDescription: echo)),
                                                 .fail(recordedOverloaded)]))
        for _ in 0..<2 {
            _ = await gateway.run(.typedWords(words)) { (reply: AIReply) -> Result<[CheckedTypedItem], AICheckFailure> in
                guard case .typedItems(let answer) = reply else {
                    return .failure(AICheckFailure(.badAnswer, "shape"))
                }
                return TypedItemsCheck.check(answer, end: .complete)
            }
        }
        let lines = gateway.log.entries.map { $0.line(calendar: london) }
        #expect(!lines.isEmpty)
        #expect(lines.allSatisfy { !$0.contains(marker) })
        let saved = String(decoding: (try? JSONEncoder().encode(gateway.log.entries)) ?? Data(), as: UTF8.self)
        #expect(!saved.contains(marker))
    }
}
