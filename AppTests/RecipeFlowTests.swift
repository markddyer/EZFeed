import EZFeedAI
import EZFeedRules
import Foundation
import Testing
import UIKit
@testable import EZFeedDev

/// Build step 4 through the app model: copy, check, owner edits, fixes with Undo, shared pages, safe downloads and
/// photo size. Every page here is made up; AI answers come from recordings: nothing here calls Claude or the web.
@MainActor
struct RecipeFlowTests {
    static let link = "https://www.example.com/recipes/made-up-lentil-soup/?utm_source=newsletter#method"

    /// A made-up recipe page with `Recipe` data, its own figures, and a fake name and email in the header.
    static let page = """
    <html><head><title>Made-up lentil soup | Example Recipes</title>
    <script type="application/ld+json">
    {"@context":"https://schema.org","@type":"Recipe","name":"Made-up lentil soup","recipeYield":"4 servings",
     "prepTime":"PT10M","cookTime":"PT25M",
     "recipeIngredient":["200g red lentils","1 onion","2 tbsp olive oil","400g tin chopped tomatoes"],
     "recipeInstructions":[{"@type":"HowToStep","text":"Soften the onion in the oil."},
                           {"@type":"HowToStep","text":"Add the lentils and tomatoes; simmer 20 minutes."}],
     "nutrition":{"@type":"NutritionInformation","calories":"250 kcal","proteinContent":"13g","saltContent":"0.4g"}}
    </script></head>
    <body><header>Signed in as Pat Example · pat@example.com</header>
    <main><h1>Made-up lentil soup</h1><p>A warming made-up soup for testing, with lentils and tomatoes.</p></main>
    </body></html>
    """

    /// A made-up page with no `Recipe` data: only text (E10, E29).
    static let textPage = """
    <html><head><title>Made-up tomato soup</title></head><body><main><h1>Made-up tomato soup</h1>
    <p>Ingredients: 1 tin chopped tomatoes, 1 onion, 500ml vegetable stock. Method: soften the onion, add the rest
    and simmer for twenty minutes, then blend until smooth and season to taste.</p></main></body></html>
    """

    func model(_ transport: any AITransport) async -> AppModel {
        let model = AppModel(launch: AppLaunch(sample: .empty, screen: .today, clock: at("2026-12-08T18:30")),
                             calendar: london, transport: transport)
        await model.start()
        return model
    }

    func copied(_ model: AppModel, link: String = link, page: String = page) async -> RecipeRecord? {
        guard case .copied(let record) = await model.copyRecipe(link: link, page: page) else { return nil }
        return record
    }

    // MARK: Copy and check (Part 6, N1, N2)

    @Test func p6_aGivenPageIsReadCheckedAndCounted() async throws {
        let model = await model(RecordedTransport())
        var steps: [CopyStep] = []
        let outcome = await model.copyRecipe(link: Self.link, page: Self.page) { steps.append($0) }
        guard case .copied(let record) = outcome else {
            Issue.record("expected a copy")
            return
        }
        #expect(steps == [.reading, .checking, .matching])
        #expect(record.link == "https://www.example.com/recipes/made-up-lentil-soup")
        #expect(record.name == "Made-up lentil soup")
        #expect(record.state == .checked)
        #expect(record.servings == 4)
        #expect(record.method.count == 2)
        #expect(record.lines.count == 4)
        #expect(record.lines.allSatisfy { $0.foodID != nil && $0.setBy == .ai })
        // E37: 2 tbsp olive oil is 28 g from the phone's own table, whatever the AI says.
        #expect(record.lines[2].grams == 28)
        #expect(model.totals(record).complete)
        #expect(model.isUsable(record))
        // The recipe joins the library as one serving, but not "My foods" (DR-4).
        let food = try #require(model.savedFood(for: record.ref))
        #expect(food.refKind == "recipe")
        #expect(model.ownFoods.isEmpty)
        // N10: the page's fake header name and email never reach the check.
        #expect(!record.pageText.contains("pat@example.com"))
        #expect(!record.pageText.contains("Pat Example"))
    }

    @Test func n2_aPinchOfSaltOnlyInTheMethodIsCounted() async throws {
        // Owner's choice C (9 Dec 2026): the method's pinch of salt gets its own line, at the phone's fixed pinch.
        let page = Self.page.replacingOccurrences(of: "Soften the onion in the oil.",
                                                  with: "Soften the onion in the oil with a pinch of salt.")
        let model = await model(RecordedTransport())
        let record = try #require(await copied(model, page: page))
        #expect(record.lines.count == 5)
        let salt = try #require(record.lines.last)
        #expect(salt.text == "Pinch of salt (in the method)")
        #expect(salt.grams == Measures.saltPinchGrams)
        #expect(salt.counts)
    }

    @Test func e16_theSameLinkOpensTheExistingCopy() async throws {
        let model = await model(RecordedTransport())
        let first = try #require(await copied(model))
        let again = await model.copyRecipe(link: "http://WWW.example.com/recipes/made-up-lentil-soup?ref=home",
                                           page: Self.page)
        guard case .existing(let record) = again else {
            Issue.record("expected the existing copy")
            return
        }
        #expect(record.id == first.id)
        #expect(model.recipes.count == 1)
    }

    @Test func e13_noLinkAndNoRecipeHaveTheirOwnLines() async {
        let model = await model(RecordedTransport())
        guard case .failed(.notALink) = await model.copyRecipe(link: "lentil soup", page: Self.page) else {
            Issue.record("expected Not a web link.")
            return
        }
        guard case .failed(.noRecipe) = await model.copyRecipe(link: "https://example.com/about",
                                                                page: "<html><body><p>Hello</p></body></html>") else {
            Issue.record("expected No recipe on this page.")
            return
        }
        #expect(model.recipes.isEmpty)
        #expect(Words.copyProblem(.noRecipe) == "No recipe on this page.")
        #expect(Words.copyProblem(.notFound) == "Page not found.")
        #expect(Words.copyProblem(.blocked) == "Site blocked the copy.")
    }

    @Test func e13_aPageTheCheckCallsNoRecipeIsNotKept() async {
        let answer = RecipeCheckAnswer(isRecipe: false, verdictGood: false, servings: 1, handsOnMinutes: 0,
                                       washingUpItems: 0, freezesWell: false)
        let model = await model(ScriptedTransport([.answer(.recipeCheck(answer))]))
        guard case .failed(.noRecipe) = await model.copyRecipe(link: Self.link, page: Self.page) else {
            Issue.record("expected No recipe on this page.")
            return
        }
        #expect(model.recipes.isEmpty)
        #expect(model.myFoods.isEmpty)
    }

    // MARK: A failed check (N12, E29, E3)

    @Test func e29_anUncheckedRecipeShowsOnlyThePagesFigures() async throws {
        let model = await model(FailingFirst(1))
        let record = try #require(await copied(model))
        #expect(record.state == .notChecked)
        #expect(record.checkTries == 1)
        // "From the page, not checked": loggable as estimated, never planned or suggested.
        let serving = model.perServing(record)
        #expect(serving[.energyKcal] == 250)
        #expect(serving[.proteinG] == 13)
        #expect(serving[.saltG] == 0.4)
        #expect(serving[.fibreG] == nil)
        #expect(model.savedFood(for: record.ref) != nil)
        #expect(!model.isUsable(record))
        #expect(model.disagreeing(record).isEmpty)
    }

    @Test func e29_aTextOnlyPageWaitsAsNotReadThenIsMatched() async throws {
        let transport = FailingFirst(1)
        let model = await model(transport)
        let record = try #require(await copied(model, link: "https://example.com/soup", page: Self.textPage))
        #expect(record.state == .notRead)
        #expect(model.savedFood(for: record.ref) == nil)
        #expect(model.perServing(record).values.isEmpty)

        // N12: when signal returns, the check reads the text (Sonnet) and one quick request matches the lines (E10).
        await model.retryWaitingRecipes()
        #expect(record.state == .checked)
        #expect(record.name == "Made-up tomato soup")
        #expect(record.lines.map(\.text) == ["1 tin chopped tomatoes", "1 onion", "500ml vegetable stock"])
        #expect(!record.hasRecipeData)
        #expect(model.savedFood(for: record.ref) != nil)
        #expect(await transport.jobs == [.recipeCheck, .recipeCheck, .recipeMatch])
    }

    @Test func n12_retriesStopAfterThreeTriesThenRetryWorks() async throws {
        let model = await model(FailingFirst(3))
        let record = try #require(await copied(model))
        await model.retryWaitingRecipes()
        await model.retryWaitingRecipes()
        #expect(record.checkTries == 3)
        #expect(record.checkFailed)
        await model.retryWaitingRecipes()
        #expect(record.checkTries == 3)
        // "Check failed · Retry": the owner's tap tries once more.
        await model.retryCheck(record)
        #expect(record.state == .checked)
    }

    @Test func e3_anOwnerEditDuringAPausedRetrySurvivesTheCheck() async throws {
        let model = await model(FailingFirst(1))
        let record = try #require(await copied(model))
        #expect(record.state == .notChecked)
        let shortlist = RecipeShortlist.make(for: IngredientLine.parse("1 onion"), own: [], table: model.table)
        let onion = try #require(shortlist.last)
        var line = record.lines[1]
        line.foodID = onion.id.choiceID
        line.grams = 150
        model.setLine(record, line)

        await model.retryWaitingRecipes()
        #expect(record.state == .checked)
        let after = try #require(record.lines.first { $0.id == line.id })
        #expect(after.setBy == .owner)
        #expect(after.grams == 150)
        #expect(after.foodID == onion.id.choiceID)
        #expect(record.lines.filter { $0.id != line.id }.allSatisfy { $0.setBy == .ai })
    }

    @Test func e3_servingsTheOwnerSetAreNeverChangedByAFix() async throws {
        let model = await model(Editing(FailingFirst(1)) {
            $0.fixes = [.init(kind: "servings", line: 0, before: "4", after: "2", reason: "page says serves 2")]
        })
        let record = try #require(await copied(model))
        model.setServings(record, 6)
        await model.retryWaitingRecipes()
        #expect(record.state == .checked)
        #expect(record.servings == 6)
        #expect(record.fixes.isEmpty)
    }

    // MARK: Fixes with their own Undo (DR-25, Design T11)

    @Test func dt11_eachFixHasItsOwnUndo() async throws {
        let model = await model(Editing(RecordedTransport()) {
            $0.fixes = [
                .init(kind: "servings", line: 0, before: "4", after: "2", reason: "page says serves 2"),
                .init(kind: "line", line: 1, before: "1 onion", after: "2 onions", reason: "method uses 2"),
            ]
        })
        let record = try #require(await copied(model))
        #expect(record.servings == 2)
        #expect(Words.checked(fixes: record.appliedFixes.count) == "Checked · 2 fixes")
        let onion = try #require(record.lines.first { $0.text == "2 onions" })
        let fixedGrams = try #require(onion.grams)
        let kcalFixed = try #require(model.perServing(record)[.energyKcal])

        // Undo the line fix: the page's words come back and the grams follow them (1 onion of 2).
        let lineFix = try #require(record.fixes.first { $0.kind == .lineText })
        model.toggleFix(record, lineFix.id)
        let undone = try #require(record.lines.first { $0.id == onion.id })
        #expect(undone.text == "1 onion")
        #expect(abs((undone.grams ?? 0) - fixedGrams / 2) < 0.01)
        #expect(try #require(model.perServing(record)[.energyKcal]) < kcalFixed)

        // Undo the servings fix: back to the page's 4.
        let servingsFix = try #require(record.fixes.first { $0.kind == .servings })
        model.toggleFix(record, servingsFix.id)
        #expect(record.servings == 4)
        #expect(Words.checked(fixes: record.appliedFixes.count) == "Checked")

        // An undone fix can be put back.
        model.toggleFix(record, lineFix.id)
        #expect(record.lines.first { $0.id == onion.id }?.text == "2 onions")
        #expect(record.lines.first { $0.id == onion.id }?.grams == fixedGrams)
    }

    @Test func n1_aCorrectedPageValueIsLabelledAndCanBeUndone() async throws {
        let model = await model(Editing(RecordedTransport()) {
            $0.figureFixes = [.init(nutrient: "saltG", unclear: false, value: 1.1, reason: "read as 1.1 g of salt")]
        })
        let record = try #require(await copied(model))
        #expect(record.correctedPageFigures.perServing[.saltG] == 1.1)
        let fix = try #require(record.fixes.first { $0.kind == .figure })
        #expect(fix.pageValue == 0.4)
        model.toggleFix(record, fix.id)
        #expect(record.correctedPageFigures.perServing[.saltG] == 0.4)
    }

    /// Owner, 11 December 2026: "Figures disagree · Salt weight?" was confusing. Plain words, and the reason.
    @Test func n1_aDifferenceIsSaidInPlainWords() async throws {
        let model = await sampleModel(.week)
        let salad = try #require(model.recipes.first { $0.name == "Made-up three bean salad" })
        let salt = try #require(model.table?.search("salt").first?.asFood)
        salad.lines = [RecipeLine(text: "Salt and pepper (to taste)", foodID: salt.id.choiceID, grams: 2, setBy: .ai)]
        salad.pageFigures = PageFigures(perServing: Nutrients([.saltG: 0.6]))
        salad.checkState = RecipeState.checked.rawValue
        #expect(model.disagreeing(salad) == [.saltG])
        #expect(model.figuresDiffer(salad) == "More salt than the page says")
        let cause = try #require(model.likelyCause(salad))
        #expect(cause.lineID == salad.lines.first?.id)
        #expect(Words.figureCause(cause) == "Recipe gives no exact amount of salt")
        // The page's figure is the higher one.
        salad.pageFigures = PageFigures(perServing: Nutrients([.saltG: 1.9]))
        #expect(model.figuresDiffer(salad) == "Less salt than the page says")
    }

    @Test func n1_theReasonFitsTheLine() {
        func cause(_ food: String, _ grams: Double, _ why: FigureCause.Why) -> String {
            Words.figureCause(FigureCause(lineID: UUID(), food: food, grams: grams, why: why))
        }
        #expect(cause("Onions, raw", 162, .guess) == "162 g of onions is a guess")
        #expect(cause("Beef, mince, raw", 500, .otherKind) == "Page may use another kind of beef")
        #expect(cause("Thai green curry paste (Australia)", 60, .guess) == "60 g is a guess")
        #expect(Words.figuresDiffer([.energyKcal], more: false) == "Fewer calories than the page says")
        #expect(Words.figuresDiffer([.fatG, .saltG], more: true) == "2 amounts differ from the page")
    }

    @Test func n1_usePageFiguresIsSavedAndUndoable() async throws {
        let model = await model(RecordedTransport())
        let record = try #require(await copied(model))
        model.setUsePageFigures(record, true)
        #expect(model.perServing(record)[.energyKcal] == 250)
        #expect(model.perServing(record)[.proteinG] == 13)
        model.setUsePageFigures(record, false)
        #expect(model.perServing(record)[.energyKcal] != 250)
    }

    @Test func e15_switchingRecipeChecksTheOtherOne() async throws {
        let two = Self.page.replacingOccurrences(of: "<script type=\"application/ld+json\">", with: """
        <script type="application/ld+json">{"@type":"Recipe","name":"Made-up flatbread",
        "recipeIngredient":["250g plain flour","150ml water"],"recipeYield":"2"}</script>
        <script type="application/ld+json">
        """)
        let model = await model(RecordedTransport())
        let record = try #require(await copied(model, page: two))
        #expect(record.pageRecipes.count == 2)
        #expect(record.name == "Made-up lentil soup")
        await model.switchRecipe(record, to: record.chosenIndex == 0 ? 1 : 0)
        #expect(record.name == "Made-up flatbread")
        #expect(record.lines.count == 2)
        #expect(record.state == .checked)
    }

    @Test func dx15_deletingARecipeRemovesItsLibraryFood() async throws {
        let model = await model(RecordedTransport())
        let record = try #require(await copied(model))
        model.deleteRecipe(record)
        #expect(model.recipes.isEmpty)
        #expect(model.myFoods.isEmpty)
    }

    // MARK: Shared pages (E14)

    @Test func e14_sharedPagesAreCopiedAtOpenAndFailuresLeaveANote() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "shared-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try SharedPage.save(SharedPage(link: Self.link, html: Self.page, savedAt: at("2026-12-08T18:00")), in: folder)
        try SharedPage.save(SharedPage(link: "https://example.com/about", html: "<p>Hi</p>",
                                       savedAt: at("2026-12-08T18:01")), in: folder)
        try Data("not json".utf8).write(to: folder.appending(path: "0-broken.json"))

        let model = await model(RecordedTransport())
        await model.importSharedPages(in: folder)
        #expect(model.recipes.count == 1)
        #expect(model.recipes.first?.state == .checked)
        #expect(model.copyNotes.map(\.problem) == [.noRecipe])
        #expect(model.copyNotes.first.map { Words.site($0.link) } == "example.com")
        #expect(SharedPage.waiting(in: folder).isEmpty)
    }

    /// The app can wake while the phone is locked: the page cannot be read then, and must still be there later.
    @Test func e14_aPageThatCannotBeReadYetIsKept() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "shared-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try SharedPage.save(SharedPage(link: Self.link, html: Self.page, savedAt: at("2026-12-08T18:00")), in: folder)
        let file = try #require(SharedPage.waiting(in: folder).first)
        let model = await model(RecordedTransport())
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        await model.importSharedPages(in: folder)
        #expect(model.recipes.isEmpty && model.copyNotes.isEmpty)
        #expect(SharedPage.waiting(in: folder).count == 1)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        await model.importSharedPages(in: folder)
        #expect(model.recipes.count == 1 && SharedPage.waiting(in: folder).isEmpty)
    }

    /// Side by side on the open Duo the app never leaves the screen: the folder tells it.
    @Test func e14_aPageThatArrivesWhileTheAppIsOpenIsNoticed() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "shared-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = await model(RecordedTransport())
        let watch = try #require(SharedFolderWatch(folder) { Task { await model.importSharedPages(in: folder) } })
        try SharedPage.save(SharedPage(link: Self.link, html: Self.page, savedAt: at("2026-12-08T18:00")), in: folder)
        for _ in 0..<100 where model.recipes.first?.state != .checked { try await Task.sleep(for: .milliseconds(50)) }
        #expect(model.recipes.first?.state == .checked)
        withExtendedLifetime(watch) {}
    }

    /// A failed page's note is still there after the app starts again.
    @Test func e14_aNoteIsKeptUntilItIsClosed() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "notes-\(UUID().uuidString)/notes.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let notes = [CopyNote(link: "https://example.com/a", problem: .blocked),
                     CopyNote(link: "https://example.com/b", problem: .noRecipe)]
        AppModel.saveCopyNotes(notes, to: file)
        #expect(AppModel.loadCopyNotes(file) == notes)
        AppModel.saveCopyNotes([], to: file)
        #expect(AppModel.loadCopyNotes(file).isEmpty)
    }

    @Test func e14_sampleModeReadsNoSharedFolder() async {
        let model = await model(RecordedTransport())
        await model.importSharedPages()
        #expect(model.recipes.isEmpty)
    }

    // MARK: Safe downloads (E20, E13) and photo size (E52)

    @Test func e20_unsafeLinksAreRefusedBeforeAnyDownload() async {
        for link in ["http://stub.example.com/page", "https://192.168.1.20/page", "https://localhost/page",
                     "https://printer.local/page"] {
            let result = await Downloader.page(URL(string: link)!, configuration: StubProtocol.configuration())
            #expect(result == .failure(.refused), "\(link)")
        }
    }

    @Test func e20_downloadsFollowTheRules() async throws {
        func page(_ path: String) async -> Result<String, DownloadProblem> {
            await Downloader.page(URL(string: "https://stub.example.com/" + path)!,
                                  configuration: StubProtocol.configuration())
        }
        #expect(try (await page("page")).get().contains("Made-up"))
        #expect(await page("missing") == .failure(.notFound))
        #expect(await page("forbidden") == .failure(.blocked))
        #expect(await page("pdf") == .failure(.notHTML))
        #expect(await page("big") == .failure(.tooBig))
        #expect(await page("to-local") == .failure(.refused))
        #expect(try (await page("hop")).get().contains("Made-up"))
    }

    @Test func e52_aBigPhotoIsSavedAtSixteenHundredPixels() throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 4_000, height: 3_000),
                                               format: { let format = UIGraphicsImageRendererFormat()
                                                   format.scale = 1
                                                   return format }())
        let photo = renderer.jpegData(withCompressionQuality: 0.8) { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4_000, height: 3_000))
        }
        let small = try #require(RecipePhoto.resized(photo))
        let size = try #require(RecipePhoto.pixelSize(small))
        #expect(size.width == 1_600)
        #expect(size.height == 1_200)
    }

    @Test func dr30_recipeLinesAreShort() {
        #expect(Words.foodsAndRecipes(38, 9) == "38 foods · 9 recipes")
        #expect(Words.foodsAndRecipes(1, 0) == "1 food")
        #expect(Words.missing(["sumac"]) == "Missing: 1 ingredient (sumac)")
        #expect(Words.missing(["sumac", "za'atar"]) == "Missing: 2 ingredients")
        #expect(Words.serves(4) == "Serves 4")
        #expect(Words.site("https://www.bbcgoodfood.com/recipes/x") == "bbcgoodfood.com")
    }
}

// MARK: - Test transports and the download stub

/// Fails the first `count` calls with no signal, then answers from the recordings.
actor FailingFirst: AITransport {
    private var left: Int
    private(set) var jobs: [AIJob] = []

    init(_ count: Int) {
        left = count
    }

    func send(_ request: AISend) async throws -> AIExchange {
        jobs.append(request.job)
        if left > 0 {
            left -= 1
            throw URLError(.notConnectedToInternet)
        }
        return try await RecordedTransport().send(request)
    }
}

/// Changes the recorded recipe check answer, for fixes.
struct Editing: AITransport {
    let base: any AITransport
    let change: @Sendable (inout RecipeCheckAnswer) -> Void

    init(_ base: any AITransport, change: @escaping @Sendable (inout RecipeCheckAnswer) -> Void) {
        self.base = base
        self.change = change
    }

    func send(_ request: AISend) async throws -> AIExchange {
        var exchange = try await base.send(request)
        if case .recipeCheck(var answer) = exchange.reply {
            change(&answer)
            exchange = AIExchange(reply: .recipeCheck(answer), tokensIn: exchange.tokensIn,
                                  tokensOut: exchange.tokensOut, model: exchange.model)
        }
        return exchange
    }
}

/// Answers downloads from a fixed table of made-up responses; nothing reaches the network.
final class StubProtocol: URLProtocol, @unchecked Sendable {
    struct Response: Sendable {
        var status = 200
        var type = "text/html; charset=utf-8"
        var body = Data()
        var location: String?
        var length: Int?
    }

    static let table: [String: Response] = [
        "/page": Response(body: Data("<html><body><h1>Made-up page</h1></body></html>".utf8)),
        "/missing": Response(status: 404),
        "/forbidden": Response(status: 403),
        "/pdf": Response(type: "application/pdf", body: Data("%PDF".utf8)),
        "/big": Response(body: Data(count: 16), length: 6_000_000),
        "/to-local": Response(status: 302, location: "https://192.168.1.20/page"),
        "/hop": Response(status: 302, location: "https://stub.example.com/page"),
    ]

    static func configuration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        return configuration
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        let response = Self.table[url.path()] ?? Response(status: 404)
        var headers = ["Content-Type": response.type]
        if let location = response.location { headers["Location"] = location }
        headers["Content-Length"] = String(response.length ?? response.body.count)
        let http = HTTPURLResponse(url: url, statusCode: response.status, httpVersion: "HTTP/1.1",
                                   headerFields: headers)!
        if let location = response.location, let next = URL(string: location) {
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: next), redirectResponse: http)
            return
        }
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: response.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
