import EZFeedAI
import EZFeedRules
import Foundation
import Synchronization
import Testing
@testable import EZFeedDev

/// A made-up scheduled service: answers by address and remembers every request. Nothing leaves the simulator.
final class FakeHuntService: Sendable {
    struct Sent: Sendable { var method: String; var path: String; var body: String; var key: String; var host: String }
    struct Rules: Sendable {
        /// Path ending -> status and body. The first match wins; everything else is 200 and "{}".
        var answers: [(String, Int, String)] = []
        var offline = false
        /// Page path ending -> its ingredient lines, or why it did not come. Any other page is a plain rice dish.
        var pages: [(String, Result<[String], DownloadProblem>)] = []
    }

    private let state = Mutex<(rules: Rules, sent: [Sent])>((Rules(), []))
    private let pagesRead = Mutex<[String]>([])
    /// The recipe pages downloaded, by path.
    var downloads: [String] { pagesRead.withLock { $0 } }

    var sent: [Sent] { state.withLock { $0.sent } }
    func clear() { state.withLock { $0.sent = [] } }
    func set(_ change: @Sendable (inout Rules) -> Void) { state.withLock { change(&$0.rules) } }

    var send: HuntService.Send {
        { request in
            let path = request.url?.path() ?? ""
            let one = Sent(method: request.httpMethod ?? "", path: path,
                           body: String(decoding: request.httpBody ?? Data(), as: UTF8.self),
                           key: request.value(forHTTPHeaderField: "x-api-key") ?? "", host: request.url?.host() ?? "")
            let rules = self.state.withLock { state in
                state.sent.append(one)
                return state.rules
            }
            if rules.offline { throw URLError(.notConnectedToInternet) }
            let found = rules.answers.first { path.hasSuffix($0.0) }
            return (Data((found?.2 ?? "{}").utf8), found?.1 ?? 200)
        }
    }

    /// The recipe sites' half: a made-up page for each link.
    var page: @Sendable (URL) async -> Result<String, DownloadProblem> {
        { link in
            self.pagesRead.withLock { $0.append(link.path()) }
            let rules = self.state.withLock { $0.rules }
            if rules.offline { return .failure(.noSignal) }
            let found = rules.pages.first { link.path().hasSuffix($0.0) }?.1 ?? .success(["200 g made-up rice"])
            return found.map { lines in
                let list = lines.map { "\"\($0)\"" }.joined(separator: ",")
                return #"""
                <html><head><title>Made-up dish</title><script type="application/ld+json">{"@type":"Recipe",
                "name":"Made-up dish","recipeYield":"4","recipeIngredient":[\#(list)]}</script></head></html>
                """#
            }
        }
    }

    /// Sunday's run, finished, with these ideas.
    func finished(_ ideas: [(link: String, name: String)], run: String = "drun_1", at started: String) {
        let list = ideas.map { #"{"link":"\#($0.link)","name":"\#($0.name)","reason":"One pot"}"# }.joined(separator: ",")
        set {
            $0.answers = [
                ("/deployment_runs", 200, #"{"data":[{"id":"\#(run)","created_at":"\#(started)","session_id":"sesn_1"}]}"#),
                ("/sessions/sesn_1", 200, #"{"status":"idle","usage":{"input_tokens":10,"output_tokens":5,"list_cost":{"amount":"16","currency":"USD"}}}"#),
                ("/events", 200, #"{"data":[{"name":"save_ideas","input":{"ideas":[\#(list)]}}]}"#),
            ]
        }
    }
}

/// Build step 7 through the app (ENG-T18, N13, E17, DR-4, DR-10, DR-26), with a made-up service.
@MainActor
struct HuntFlowTests {
    let service = FakeHuntService()
    static let key = "sk-ant-made-up"

    /// The made-up day. Turned on on Wednesday 9 December 2026; Monday 14 December is the first open after a hunt.
    func model(clock: String = "2026-12-14T09:00", on: Bool = true, memory: HuntMemory? = nil,
               key: MemoryHuntKey? = nil, sample: SampleData = .day) async -> AppModel {
        var hunt = HuntState(key: key ?? MemoryHuntKey(on ? Self.key : nil), send: service.send, page: service.page,
                             deployment: "depl_1")
        if on { hunt.memory = memory ?? HuntMemory(turnedOnAt: at("2026-12-09T12:00")) }
        let model = AppModel(launch: AppLaunch(sample: sample, screen: .today, clock: at(clock)), calendar: london,
                             hunt: hunt)
        await model.start()
        return model
    }

    static func ideas(_ range: ClosedRange<Int>) -> [(link: String, name: String)] {
        range.map { ("https://www.nhs.uk/recipes/made-up-\($0)", "Made-up dish \($0)") }
    }

    static let sunday = "2026-12-13T16:02:00Z"

    // MARK: Reading Sunday's ideas

    @Test func n13_sundaysIdeasShowAndTheirLinksGoBack() async throws {
        service.finished(Self.ideas(1...10), at: Self.sunday)
        let model = await model()
        #expect(model.newThisWeek == NewThisWeek(ideas: [], first: true, nothingNew: false))
        await model.huntIfDue()

        let new = try #require(model.newThisWeek)
        #expect(new.ideas.map(\.name) == (1...5).map { "Made-up dish \($0)" })
        #expect(!new.first && !new.nothingNew)
        #expect(Words.newThisWeek(new) == "New this week")
        // E19: nothing was copied.
        #expect(model.recipes.isEmpty)
        // N13: the next run knows these 5 links; the 5 never shown may come again.
        let update = try #require(service.sent.last)
        #expect(update.method == "POST" && update.path == "/v1/deployments/depl_1")
        #expect(update.body.contains("made-up-5") && !update.body.contains("made-up-6"))
        // DR-28: the run's own cost, once.
        let log = model.gateway.log.entries.filter { $0.job == .hunt }
        #expect(log.map(\.cost) == [0.16])

        // The next open only asks for a newer hunt.
        service.clear()
        await model.huntIfDue()
        #expect(service.sent.map(\.path) == ["/v1/deployment_runs"])
    }

    @Test func n13_aSeenLinkNeverComesBack() async throws {
        service.finished(Self.ideas(1...5), at: Self.sunday)
        let model = await model()
        await model.huntIfDue()
        let record = try #require(model.huntRecords.first)
        // One week on: the same 5 and 3 new ones.
        record.startedAt = at("2026-12-06T16:02")
        model.persist()
        model.reload()
        service.finished(Self.ideas(1...8), run: "drun_2", at: Self.sunday)
        await model.huntIfDue()
        let new = try #require(model.newThisWeek)
        #expect(new.ideas.map(\.name) == (6...8).map { "Made-up dish \($0)" })
        #expect(Words.newThisWeek(new) == "3 new this week")
    }

    @Test func e5_theNeverListHidesAnIdeaNowAndLater() async throws {
        service.finished([("https://www.nhs.uk/recipes/a", "Made-up mushroom soup"),
                          ("https://www.nhs.uk/recipes/b", "Made-up bean chilli")], at: Self.sunday)
        let model = await model()
        model.addNever("mushrooms")
        await model.huntIfDue()
        #expect(model.newThisWeek?.ideas.map(\.name) == ["Made-up bean chilli"])
        model.addNever("beans")
        #expect(model.newThisWeek?.ideas.isEmpty == true)
    }

    /// A hunt from before it was turned on (a test, or an earlier phone) is not this owner's.
    /// Owner, 11 December 2026: "Not keen on" hides a recipe with that main ingredient, also when its name does not
    /// show it, and the hunt is told. Nothing else in the app changes.
    @Test func n13_aFoodTheOwnerIsNotKeenOnIsLeftOut() async throws {
        service.finished([("https://www.nhs.uk/recipes/a", "Made-up lamb traybake"),
                          ("https://www.nhs.uk/recipes/b", "Made-up aubergine dip"),
                          ("https://www.nhs.uk/recipes/c", "Made-up bean chilli")], at: Self.sunday)
        service.set { $0.answers[2].2 = $0.answers[2].2.replacingOccurrences(
            of: #""name":"Made-up lamb traybake""#, with: #""name":"Made-up lamb traybake","main":["lamb","aubergines"]"#) }
        let model = await model()
        await model.huntIfDue()
        #expect(model.newThisWeek?.ideas.count == 3)
        // Hidden at once, and the next hunt knows.
        model.addDisliked(" aubergine ")
        #expect(model.newThisWeek?.ideas.map(\.name) == ["Made-up bean chilli"])
        await model.huntIfDue()
        #expect(try #require(service.sent.last { $0.method == "POST" }).body.contains("Not keen on: aubergine"))
        // Softer than the "never" list: nothing is blocked anywhere else.
        #expect(model.neverList.isEmpty)
        model.removeDisliked("aubergine")
        #expect(model.newThisWeek?.ideas.count == 3 && model.dislikeList.words.isEmpty)
    }

    /// Owner, 11 December 2026: the hunt's list of main ingredients can miss one, so the phone reads the page's own.
    @Test func n13_aMainIngredientTheHuntMissedIsStillFound() async throws {
        service.finished([("https://www.nhs.uk/recipes/a", "Made-up lamb traybake"),
                          ("https://www.nhs.uk/recipes/b", "Made-up spiced rice"),
                          ("https://www.nhs.uk/recipes/c", "Made-up bean chilli")], at: Self.sunday)
        service.set { $0.pages = [("/a", .success(["400 g lamb", "2 large aubergines, cubed"])),
                                  ("/b", .success(["300 g rice", "1 tsp aubergine powder", "2 tbsp sesame oil"]))] }
        let model = await model()
        model.addDisliked("aubergine")
        await model.huntIfDue()
        #expect(model.newThisWeek?.ideas.map(\.name) == ["Made-up spiced rice", "Made-up bean chilli"])
        // The "never" list counts any amount, and a word added later hides at once.
        model.addNever("sesame")
        #expect(model.newThisWeek?.ideas.map(\.name) == ["Made-up bean chilli"])
    }

    /// Owner, 11 December 2026: a look before "Copy". The page came with the hunt, so it opens with no download.
    @Test func n13_aPreviewShowsThePageAndCopiesNothing() async throws {
        service.finished(Self.ideas(1...1), at: Self.sunday)
        service.set { $0.pages = [("made-up-1", .success(["400 g lamb", "1 onion"]))] }
        let model = await model()
        await model.huntIfDue()
        #expect(service.downloads == ["/recipes/made-up-1"])
        service.set { $0.offline = true }
        let page = try await model.preview(try #require(model.newThisWeek?.ideas.first)).get()
        #expect(page.ingredients == ["400 g lamb", "1 onion"] && page.servings == 4)
        #expect(service.downloads.count == 1 && model.recipes.isEmpty)
    }

    /// An idea saved before this version has no page: it is read at the first preview, and kept.
    @Test func n13_anOlderIdeasPageIsReadOnce() async throws {
        let model = await model(sample: .week)
        let idea = try #require(model.newThisWeek?.ideas.first { $0.page == nil })
        service.set { $0.offline = true }
        #expect(await model.preview(idea) == .failure(.noSignal))
        service.set { $0.offline = false }
        #expect(try await model.preview(idea).get().ingredients == ["200 g made-up rice"])
        let kept = try #require(model.newThisWeek?.ideas.first { $0.link == idea.link })
        #expect(kept.page?.servings == 4 && kept.name == idea.name && kept.reason == idea.reason)
        let before = service.downloads.count
        _ = await model.preview(kept)
        #expect(service.downloads.count == before && model.newThisWeek?.ideas.count == 5)
    }

    @Test func n13_thePreviewSaysWhatThePageSays() {
        #expect(Words.previewChips(PageRecipe(name: "", servings: 4, prepMinutes: 15, cookMinutes: 45,
                                              nutrition: ["calories": "430 kcal"]))
                == ["60 min", "Serves 4", "Page says 430 kcal"])
        #expect(Words.previewChips(PageRecipe(name: "", totalMinutes: 480)) == ["8 h"])
        #expect(Words.previewChips(PageRecipe(name: "", totalMinutes: 95)) == ["1 h 35 min"])
        #expect(Words.previewChips(PageRecipe(name: "")) == [])
    }

    @Test func e5_anIdeaWhosePageCannotBeReadIsLeftOut() async {
        service.finished(Self.ideas(1...7), at: Self.sunday)
        service.set { $0.pages = [("made-up-1", .failure(.notFound)), ("made-up-3", .success([]))] }
        let model = await model()
        await model.huntIfDue()
        #expect(model.newThisWeek?.ideas.map(\.name) == [2, 4, 5, 6, 7].map { "Made-up dish \($0)" })
    }

    /// The signal goes after the answer came: nothing is lost, and the cost counts once. Also for a hunt by hand.
    @Test(arguments: [("2026-12-14T09:00", "2026-12-13T16:02:00Z"), ("2026-12-11T10:05", "2026-12-11T10:00:00Z")])
    func n12_noSignalForThePagesIsAskedAgain(clock: String, started: String) async {
        service.finished(Self.ideas(1...5), at: started)
        service.set { $0.pages = [("", .failure(.noSignal))] }
        let model = await model(clock: clock)
        for _ in 1...5 { await model.huntIfDue() }
        #expect(model.newThisWeek?.ideas.isEmpty == true && model.newThisWeek?.nothingNew == false)
        #expect(model.hunt.memory.tries == 0)
        service.set { $0.pages = [] }
        await model.huntIfDue()
        #expect(model.newThisWeek?.ideas.count == 5)
        #expect(model.gateway.log.entries.filter { $0.job == .hunt }.map(\.cost) == [0.16])
    }

    /// A hotel's sign-in page answers for every site: that is a failed read, not "no new ideas".
    @Test func e17_noPageReadableIsATry() async {
        service.finished(Self.ideas(1...5), at: Self.sunday)
        service.set { $0.pages = [("", .success([]))] }
        let model = await model()
        await model.huntIfDue()
        #expect(model.hunt.memory.tries == 1 && model.newThisWeek?.nothingNew == false)
        service.set { $0.pages = [] }
        await model.huntIfDue()
        #expect(model.newThisWeek?.ideas.count == 5)
    }

    @Test func dr10_beforeTheFirstSundayAnOlderHuntIsNotRead() async {
        service.finished(Self.ideas(1...5), at: "2026-12-08T21:40:00Z")
        let model = await model(clock: "2026-12-12T09:00")
        await model.huntIfDue()
        #expect(model.newThisWeek == NewThisWeek(ideas: [], first: true, nothingNew: false))
        #expect(!service.sent.contains { $0.path.contains("/sessions/") })
    }

    // MARK: A hunt started by hand, on any day

    @Test func n13_aHuntStartedByHandShows() async throws {
        service.finished(Self.ideas(1...5), run: "drun_hand", at: "2026-12-11T10:00:00Z")
        let model = await model(clock: "2026-12-11T10:05")
        await model.huntIfDue()
        #expect(model.newThisWeek?.ideas.map(\.name) == (1...5).map { "Made-up dish \($0)" })
        #expect(model.newThisWeek?.first == false)
        // N13: Sunday's hunt knows these links.
        #expect(try #require(service.sent.last).body.contains("made-up-5"))
        // Read once, paid for once.
        service.clear()
        await model.huntIfDue()
        #expect(service.sent.map(\.path) == ["/v1/deployment_runs"])
        #expect(model.gateway.log.entries.filter { $0.job == .hunt }.map(\.cost) == [0.16])
    }

    @Test func n13_sundayStillComesAfterAHuntStartedByHand() async throws {
        service.finished(Self.ideas(1...5), run: "drun_hand", at: Self.sunday)
        let model = await model()
        await model.huntIfDue()
        // As if that hunt had run on the Friday before.
        try #require(model.huntRecords.first).startedAt = at("2026-12-11T10:00")
        model.persist()
        model.reload()
        service.finished(Self.ideas(4...8), run: "drun_sunday", at: Self.sunday)
        await model.huntIfDue()
        #expect(model.newThisWeek?.ideas.map(\.name) == (6...8).map { "Made-up dish \($0)" })
    }

    @Test func n13_aFaultInAHuntStartedByHandIsNoFailedWeek() async {
        service.finished(Self.ideas(1...5), run: "drun_hand", at: "2026-12-11T10:00:00Z")
        service.set { $0.answers[2] = ("/events", 529, "{}") }
        let model = await model(clock: "2026-12-11T10:05")
        for _ in 1...6 { await model.huntIfDue() }
        #expect(model.newThisWeek == NewThisWeek(ideas: [], first: true, nothingNew: false))
        #expect(model.hunt.memory.tries == 0 && model.hunt.problem == nil)
        // Asked again at the next open, so it is not lost.
        service.finished(Self.ideas(1...5), run: "drun_hand", at: "2026-12-11T10:00:00Z")
        await model.huntIfDue()
        #expect(model.newThisWeek?.ideas.count == 5)
    }

    @Test func e17_aLateHuntReplacesNoNewIdeas() async {
        service.set { $0.answers = [("/deployment_runs", 200, #"{"data":[]}"#)] }
        let model = await model()
        for _ in 1...4 { await model.huntIfDue() }
        #expect(model.newThisWeek?.nothingNew == true)
        service.finished(Self.ideas(1...5), run: "drun_hand", at: "2026-12-14T08:50:00Z")
        await model.huntIfDue()
        #expect(model.newThisWeek?.ideas.count == 5 && model.newThisWeek?.nothingNew == false)
    }

    // MARK: Failures (E17, N12)

    @Test func e17_aGarbledAnswerIsTriedFourTimesThenSaysSo() async throws {
        service.finished([], at: Self.sunday)
        service.set { $0.answers[2] = ("/events", 200, #"{"data":[{"name":"save_ideas","input":{"ideas":"oops"}}]}"#) }
        let model = await model(sample: .week)
        let old = try #require(model.huntRecords.first)
        old.startedAt = at("2026-12-06T16:02")
        model.persist()
        model.reload()
        for open in 1...4 {
            #expect(model.newThisWeek?.nothingNew == false, "open \(open)")
            await model.huntIfDue()
        }
        // Last week's list stays, with the line under it.
        let new = try #require(model.newThisWeek)
        #expect(new.nothingNew && new.ideas.count == 5)
        service.clear()
        await model.huntIfDue()
        // The same run is not read again.
        #expect(!service.sent.contains { $0.path.contains("/sessions/") })
        // Its cost still counts once.
        #expect(model.gateway.log.entries.filter { $0.job == .hunt && $0.failure == nil }.count == 1)
    }

    @Test func n12_noSignalIsNotATry() async {
        service.set { $0.offline = true }
        let model = await model()
        for _ in 1...6 { await model.huntIfDue() }
        #expect(model.newThisWeek?.nothingNew == false && model.hunt.memory.tries == 0)
        #expect(model.hunt.problem == .noSignal)
        service.finished(Self.ideas(1...5), at: Self.sunday)
        service.set { $0.offline = false }
        await model.huntIfDue()
        #expect(model.newThisWeek?.ideas.count == 5 && model.hunt.problem == nil)
    }

    @Test func n12_aRunThatNeverStartedWaitsForNextWeek() async {
        service.set { $0.answers = [("/deployment_runs", 200,
            #"{"data":[{"id":"drun_1","created_at":"2026-12-13T16:02:00Z","session_id":null}]}"#)] }
        let model = await model()
        await model.huntIfDue()
        #expect(model.newThisWeek == NewThisWeek(ideas: [], first: false, nothingNew: true))
    }

    @Test func e17_aRunStillWorkingIsReadAtTheNextOpen() async {
        service.finished(Self.ideas(1...5), at: Self.sunday)
        service.set { $0.answers[1] = ("/sessions/sesn_1", 200, #"{"status":"running"}"#) }
        let model = await model(clock: "2026-12-13T16:11")
        await model.huntIfDue()
        #expect(model.newThisWeek?.ideas.isEmpty == true && model.hunt.memory.tries == 0)
        service.finished(Self.ideas(1...5), at: Self.sunday)
        await model.huntIfDue()
        #expect(model.newThisWeek?.ideas.count == 5)
    }

    // MARK: Food rules and targets

    @Test func n10_onlyFoodRulesAndLinksAreSentAndOnlyToAnthropic() async throws {
        let model = await model(clock: "2026-12-12T09:00")
        model.addNever("olives")
        await model.huntIfDue()
        let body = try #require(service.sent.last { $0.method == "POST" }).body
        #expect(body.contains("olives"))
        for word in ["kg", "cm", "age", "weight", "kcal", "goal"] { #expect(!body.lowercased().contains("\"\(word)"), "\(word)") }
        #expect(service.sent.allSatisfy { $0.host == "api.anthropic.com" && $0.key == Self.key })
    }

    @Test func dr26_targetsOffPausesTheHuntAndHidesIt() async {
        let model = await model(clock: "2026-12-12T09:00")
        await model.huntIfDue()
        model.editProfile { $0.sex = Sex.female.rawValue; $0.pregnant = true }
        #expect(model.newThisWeek == nil)
        service.clear()
        await model.huntIfDue()
        #expect(service.sent.map(\.path) == ["/v1/deployments/depl_1/pause"])
        // Paused once, not at each open.
        await model.huntIfDue()
        #expect(service.sent.count == 1)
        model.editProfile { $0.pregnant = false }
        await model.huntIfDue()
        #expect(service.sent.last?.path == "/v1/deployments/depl_1/unpause")
        #expect(model.newThisWeek != nil)
    }

    // MARK: On and off

    @Test func n13_theKeyIsKeptOnlyWhenTheServiceAcceptsIt() async {
        let key = MemoryHuntKey()
        let model = await model(on: false, key: key)
        #expect(model.newThisWeek == nil)
        #expect(await model.turnOnHunt(key: "not a key") == .badKey)
        #expect(service.sent.isEmpty)
        service.set { $0.answers = [("/deployments/depl_1", 401, "{}")] }
        #expect(await model.turnOnHunt(key: Self.key) == .badKey)
        #expect(key.read() == nil && !model.huntOn)

        service.set { $0.answers = [] }
        service.clear()
        #expect(await model.turnOnHunt(key: "  \(Self.key)\n") == nil)
        #expect(key.read() == Self.key && model.huntOn)
        #expect(service.sent.map(\.path) == ["/v1/deployments/depl_1", "/v1/deployments/depl_1", "/v1/deployments/depl_1/unpause"])
        #expect(model.newThisWeek?.first == true)
    }

    @Test func n13_turningItOffStopsTheServiceFirst() async {
        let key = MemoryHuntKey(Self.key)
        let model = await model(key: key)
        service.set { $0.offline = true }
        // No signal: it would go on costing money, so it stays on.
        #expect(await model.turnOffHunt() == .noSignal)
        #expect(model.huntOn && key.read() != nil)
        service.set { $0.offline = false }
        #expect(await model.turnOffHunt() == nil)
        #expect(service.sent.last?.path == "/v1/deployments/depl_1/pause")
        #expect(!model.huntOn && key.read() == nil && model.newThisWeek == nil)
    }

    @Test func n13_aPhoneWithNoKeySaysSo() async {
        let model = await model(key: MemoryHuntKey())
        await model.huntIfDue()
        #expect(service.sent.isEmpty && model.hunt.problem == .badKey)
    }

    @Test func n13_aNewKeyStillReadsTheSundayThatIsReady() async {
        service.finished(Self.ideas(1...5), at: Self.sunday)
        let key = MemoryHuntKey()
        let model = await model(key: key)
        await model.huntIfDue()
        #expect(model.hunt.problem == .badKey)
        #expect(await model.turnOnHunt(key: Self.key) == nil)
        await model.huntIfDue()
        #expect(model.newThisWeek?.ideas.count == 5)
    }

    @Test func n13_aKeyThatStopsWorkingIsNotNoIdeas() async {
        service.set { $0.answers = [("/deployment_runs", 401, "{}")] }
        let model = await model()
        for _ in 1...6 { await model.huntIfDue() }
        #expect(model.hunt.problem == .badKey)
        #expect(model.hunt.memory.tries == 0 && model.newThisWeek?.nothingNew == false)
        // A new key, and the same Sunday is read.
        service.finished(Self.ideas(1...5), at: Self.sunday)
        #expect(await model.turnOnHunt(key: Self.key + "-2") == nil)
        await model.huntIfDue()
        #expect(model.newThisWeek?.ideas.count == 5 && model.hunt.problem == nil)
    }

    /// The key is in this phone's Keychain only.
    @Test func n13_theKeychainKeepsAndForgetsTheKey() {
        let store = KeychainHuntKey()
        #expect(store.read() == nil)
        #expect(store.save("sk-ant-made-up-test"))
        #expect(store.read() == "sk-ant-made-up-test")
        store.delete()
        #expect(store.read() == nil)
    }

    /// The app's own requests against the real service: reads only, so it costs nothing and changes nothing. Off unless
    /// asked for: TEST_RUNNER_EZFEED_HUNT_LIVE=1 (needs the development key, the hunt's ID and one finished run).
    @Test(.enabled(if: ProcessInfo.processInfo.environment["EZFEED_HUNT_LIVE"] == "1"))
    func n13_theRealServiceIsReadable() async throws {
        let key = try #require(Bundle.main.object(forInfoDictionaryKey: "ClaudeDevAPIKey") as? String)
        let live = HuntService(deployment: try #require(HuntService.deployment), key: key, send: HuntService.live)
        try await live.check()
        let run = try #require(try await live.runs().first { $0.session != nil })
        let session = try await live.session(try #require(run.session))
        #expect(!session.working && session.dollars > 0 && session.tokensIn > 0)
        let ideas = HuntCheck.ideas(in: try await live.answer(try #require(run.session)))
        #expect(!ideas.isEmpty)
        // The phone can read the ingredients on these pages (one may be down).
        let pages = await AppModel.readPages(ideas, page: { await Downloader.page($0) })
        #expect(pages.read.count >= ideas.count - 1)
        for idea in pages.read {
            let main = (idea.ingredients ?? []).filter { DislikeList.isMainAmount($0, servings: idea.servings) }
            print("hunt page:", idea.name, "| serves", idea.servings ?? 0, "| lines", idea.ingredients?.count ?? 0,
                  "| main:", main.joined(separator: "; "), "| small:",
                  (idea.ingredients ?? []).filter { !main.contains($0) }.joined(separator: "; "))
        }
        // A wrong key is named as such.
        let wrong = HuntService(deployment: live.deployment, key: "sk-ant-made-up", send: HuntService.live)
        await #expect(throws: HuntProblem.badKey) { try await wrong.check() }
    }

    @Test func dx5_sampleModeNeverUsesTheLiveService() {
        let launch = AppLaunch(sample: .week, screen: .today, clock: at("2026-12-08T12:30"))
        #expect(AppModel.hunt(for: launch).key is MemoryHuntKey)
        #expect(AppModel.hunt(for: launch).file == nil)
    }
}
