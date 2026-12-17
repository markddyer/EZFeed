import EZFeedAI
import EZFeedRules
import Foundation
import os

/// DR-10: "Recipe copy in progress: four steps that tick off in place."
enum CopyStep: Int, CaseIterable, Sendable {
    case downloading, reading, checking, matching
}

/// E13, DR-10: why a copy made no recipe. Each has its own plain line.
enum CopyProblem: String, Codable {
    case notALink, blocked, notFound, noRecipe, noSignal
}

/// E14: a shared page that made no recipe, with its message and "Try again".
struct CopyNote: Identifiable, Equatable, Codable {
    var id = UUID()
    var link: String
    var problem: CopyProblem
}

enum CopyOutcome {
    /// A new copy; it may still wait for its check (N12).
    case copied(RecipeRecord)
    /// E16: the link was copied before; the existing copy opens.
    case existing(RecipeRecord)
    case failed(CopyProblem)
}

/// DR-25: one fix from the check, with its own Undo. Kept on the recipe as JSON.
struct RecipeFix: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case servings, lineText, lineAdded, figure }

    var id = UUID()
    var kind: Kind
    /// The line it changed (lineText, lineAdded).
    var lineID: UUID?
    var before: String
    var after: String
    var reason: String
    var undone = false
    /// lineText: the line's grams with the page's words and with the fixed words; lineAdded: the added line.
    var gramsBefore: Double?
    var gramsAfter: Double?
    var addedLine: RecipeLine?
    /// figure: which value, and the page's printed value (nil when the page's value was impossible).
    var nutrient: Nutrient?
    var pageValue: Double?
    var correctedValue: Double?
    /// servings.
    var servingsBefore: Double?
    var servingsAfter: Double?
}

/// N12, E29: a recipe's check state.
enum RecipeState: String {
    case notChecked, checked, notRead, noRecipe
}

/// E63 (R26): a recipe's page read its stored lines about ten times for each draw. Each recipe's decoded lines are kept
/// here until its stored text changes.
final class DecodedLines: @unchecked Sendable {
    static let shared = DecodedLines()
    private let lock = NSLock()
    private var kept: [UUID: (stored: Data, lines: [RecipeLine])] = [:]
    /// How often the stored text was decoded (the test's count).
    private(set) var decodes = 0

    func lines(of id: UUID, stored: Data) -> [RecipeLine] {
        lock.lock()
        defer { lock.unlock() }
        if let hit = kept[id], hit.stored == stored { return hit.lines }
        let lines = (try? JSONDecoder().decode([RecipeLine].self, from: stored)) ?? []
        decodes += 1
        if kept.count >= 300 { kept.removeAll() }
        kept[id] = (stored, lines)
        return lines
    }
}

extension RecipeRecord {
    var state: RecipeState { RecipeState(rawValue: checkState) ?? .notChecked }

    /// E63: decoded once, and kept until the stored text changes.
    var lines: [RecipeLine] {
        get { DecodedLines.shared.lines(of: id, stored: linesJSON) }
        set { linesJSON = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var fixes: [RecipeFix] {
        get { (try? JSONDecoder().decode([RecipeFix].self, from: fixesJSON)) ?? [] }
        set { fixesJSON = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var pageFigures: PageFigures {
        get { (try? JSONDecoder().decode(PageFigures.self, from: pageFiguresJSON)) ?? PageFigures() }
        set { pageFiguresJSON = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var pageRecipes: [PageRecipe] {
        get { (try? JSONDecoder().decode([PageRecipe].self, from: pageRecipesJSON)) ?? [] }
        set { pageRecipesJSON = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    /// N1: the page's figures with the check's corrections applied ("corrected"); an uncorrectable one is unclear.
    var correctedPageFigures: PageFigures {
        var figures = pageFigures
        for fix in fixes where fix.kind == .figure && !fix.undone {
            guard let nutrient = fix.nutrient else { continue }
            if let value = fix.correctedValue {
                figures.perServing[nutrient] = value
                figures.unclear.removeAll { $0 == nutrient }
            } else {
                figures.perServing[nutrient] = nil
                if !figures.unclear.contains(nutrient) { figures.unclear.append(nutrient) }
            }
        }
        return figures
    }

    /// The fixes still applied, for "Checked · 2 fixes" (DR-25).
    var appliedFixes: [RecipeFix] { fixes.filter { !$0.undone } }

    /// N12: after 3 failed tries: "Check failed · Retry".
    var checkFailed: Bool { (state == .notChecked || state == .notRead) && checkTries >= 3 }

    /// N18: a pinch of spice and a "to serve" line do not count.
    var scoredIngredients: Int { lines.filter { !$0.negligible && !$0.toServe }.count }

    /// N18.
    var lazyScore: Double {
        LazyScore.score(handsOnMinutes: handsOnMinutes, washingUpItems: washingUpItems, ingredients: scoredIngredients,
                        freezesWell: freezesWell, servings: servings)
    }

    /// DR-35: the page's preparation and cooking minutes together; nil when it gives none.
    var totalMinutes: Double? {
        let total = prepMinutes + cookMinutes
        return total > 0 ? Double(total) : nil
    }

    var ref: FoodRef { .recipe(id) }
}

extension AppModel {
    private static let recipeLog = Logger(subsystem: "EZFeed", category: "recipe")

    // MARK: Copy (Part 6)

    /// E16: the copy already made from this link.
    func recipe(forLink link: URL) -> RecipeRecord? {
        recipes.first { $0.link == link.absoluteString }
    }

    func recipe(_ id: UUID) -> RecipeRecord? { recipes.first { $0.id == id } }

    /// Part 6: link (and, from Safari's Share button, the page as Safari showed it, E14) -> download if needed ->
    /// `Recipe` data -> AI check -> CoFID. The copy is saved before the check, so a failed check leaves it "Not
    /// checked yet" (N12, E29). Every step here follows the owner's tap (E19).
    func copyRecipe(link text: String, page: String? = nil, again: Bool = false,
                    step: @escaping (CopyStep) -> Void = { _ in }) async -> CopyOutcome {
        guard let link = SafeLink.tidy(text) else { return .failed(.notALink) }
        if !again, let existing = recipe(forLink: link) { return .existing(existing) }
        var html = page ?? ""
        if html.isEmpty {
            step(.downloading)
            guard !launch.isSample else { return .failed(.blocked) }
            switch await Downloader.page(link) {
            case .success(let downloaded): html = downloaded
            case .failure(.notFound): return .failed(.notFound)
            case .failure(.notHTML): return .failed(.noRecipe)
            case .failure(.noSignal): return .failed(.noSignal)
            case .failure: return .failed(.blocked)
            }
            // E16: the same link may have been copied while this one downloaded.
            if !again, let existing = recipe(forLink: link) { return .existing(existing) }
        }
        step(.reading)
        guard let record = makeRecipe(link: link, html: html) else { return .failed(.noRecipe) }
        context?.insert(record)
        syncRecipeFood(record)
        persist()
        reload()
        if let photo = record.pageRecipes[safe: record.chosenIndex]?.imageLinks.first {
            Task { await fetchPhoto(record, from: photo) }
        }
        step(.checking)
        let result = await check(record, step: step)
        // E13: the check found no recipe: this new copy was never shown, so it is not kept.
        if result == .noRecipe {
            removeRecipe(record)
            return .failed(.noRecipe)
        }
        return .copied(record)
    }

    /// Reads the page into a new, unsaved recipe: the `Recipe` data (E15's pick), its figures (N1) and the cut-down
    /// text (N11, E31, E61). Nil when the page has neither `Recipe` data nor text.
    func makeRecipe(link: URL, html: String) -> RecipeRecord? {
        let recipes = RecipeData.recipes(inHTML: html)
        // E62 (R3): a list page is not a recipe: "No recipe on this page.", with no AI call.
        guard recipes.isEmpty || recipes.contains(where: { !$0.isListPage }) else { return nil }
        let title = RecipeData.pageTitle(inHTML: html)
        let text = PageText.mainText(html: html)
        guard !recipes.isEmpty || text.count >= 100 else { return nil }
        let record = RecipeRecord()
        record.link = link.absoluteString
        record.pageRecipes = recipes
        if recipes.isEmpty {
            // E10, E29: no `Recipe` data: the check reads the text; until then "Not read yet", no figures.
            record.hasRecipeData = false
            record.checkState = RecipeState.notRead.rawValue
            record.name = String(title.prefix(120))
            record.pageText = PageText.cut(text: text, recipeDataCount: 0).text
            record.cutShort = text.count > record.pageText.count
        } else {
            let pick = RecipePick.pick(recipes, title: title)
            record.chosenIndex = pick.index
            record.pickUnsure = pick.unsure
            apply(recipes[pick.index], to: record, pageText: text)
        }
        return record
    }

    /// The chosen `Recipe` data onto the record (a first copy, or E15's switch).
    private func apply(_ recipe: PageRecipe, to record: RecipeRecord, pageText text: String) {
        record.hasRecipeData = true
        record.checkState = RecipeState.notChecked.rawValue
        record.name = String((recipe.name.isEmpty ? record.name : recipe.name).prefix(120))
        record.servings = recipe.servings ?? 0
        record.servingsSetBy = LineSetBy.page.rawValue
        record.yieldText = recipe.yieldText
        record.prepMinutes = recipe.prepMinutes ?? 0
        record.cookMinutes = recipe.cookMinutes ?? 0
        record.method = recipe.method
        // N2 (owner's choice C): a pinch of salt only the method names gets its own line.
        let methodSalt = MethodSalt.line(method: recipe.method, ingredients: recipe.ingredients)
        record.lines = (recipe.ingredients + (methodSalt.map { [$0] } ?? [])).map { RecipeLine(text: $0, setBy: .page) }
        record.fixes = []
        record.usePageFigures = false
        let cut = PageText.cut(text: text, recipeDataCount: recipe.checkText.count)
        record.pageText = cut.text
        record.cutShort = cut.cutShort
        record.pageFigures = PageFigures.read(recipe.nutrition, pageText: text)
        record.checkTries = 0
        record.firstTryAt = nil
    }

    /// E15: "This page has 3 recipes": the owner picks another; it is checked again.
    func switchRecipe(_ record: RecipeRecord, to index: Int) async {
        let recipes = record.pageRecipes
        guard recipes.indices.contains(index), index != record.chosenIndex else { return }
        record.chosenIndex = index
        record.pickUnsure = false
        // The kept text is already cut down; it is the same page.
        apply(recipes[index], to: record, pageText: record.pageText)
        syncRecipeFood(record)
        persist()
        reload()
        _ = await check(record)
    }

    // MARK: Check (N12)

    enum CheckResult: Equatable { case checked, failed, noRecipe, busy }

    /// One check try. A failure leaves the copy as it is, "Not checked yet" or "Not read yet", for a retry when
    /// signal returns (up to 3 in 24 hours, N12).
    @discardableResult
    func check(_ record: RecipeRecord, step: (CopyStep) -> Void = { _ in }) async -> CheckResult {
        let key = "recipe:" + record.id.uuidString
        guard !busyBarcodes.contains(key) else { return .busy }
        busyBarcodes.insert(key)
        defer { busyBarcodes.remove(key) }
        if record.firstTryAt == nil { record.firstTryAt = now }
        record.checkTries += 1
        persist()

        let recipe = record.hasRecipeData ? record.pageRecipes[safe: record.chosenIndex] : nil
        // E3: the request is built from the lines as they are now; the answer is applied by line ID later.
        let sent = record.lines
        let own = myFoods.filter { $0.refKind != "recipe" }.map(\.food)
        let shortlists = sent.map { RecipeShortlist.make(for: IngredientLine.parse($0.text), own: own, table: table) }
        let request = RecipeCheckRequest(
            recipeData: recipe?.checkText ?? "", pageText: record.pageText, cutShort: record.cutShort,
            lines: zip(sent, shortlists).map { line, list in
                .init(text: line.text, choices: list.map { AIChoice(id: $0.id.choiceID, name: $0.name) },
                      phoneGrams: Measures.grams(IngredientLine.parse(line.text)))
            })
        let result = await gateway.run(.recipeCheck(request)) { (reply: AIReply) -> Result<CheckedRecipe, AICheckFailure> in
            guard case .recipeCheck(let answer) = reply else { return .failure(AICheckFailure(.badAnswer, "shape")) }
            return RecipeCheck.check(answer, request: request, end: .complete)
        }
        guard case .success(let checked) = result else {
            persist()
            return .failed
        }
        guard checked.isRecipe else {
            record.checkState = RecipeState.noRecipe.rawValue
            persist()
            reload()
            return .noRecipe
        }
        step(.matching)
        if record.hasRecipeData {
            applyCheck(checked, to: record, sent: sent, request: request)
        } else {
            guard await matchTextLines(checked, record: record) else {
                persist()
                return .failed
            }
        }
        record.checkState = RecipeState.checked.rawValue
        record.checkedAt = now
        record.checkModel = AIModels.model(for: AIJob.recipeCheck.tier).id
        record.verdictGood = checked.verdictGood
        record.verdictReason = checked.verdictGood ? "" : checked.verdictReason
        if let minutes = checked.handsOnMinutes { record.handsOnMinutes = minutes }
        if let items = checked.washingUpItems { record.washingUpItems = items }
        record.freezesWell = checked.freezesWell
        syncRecipeFood(record)
        persist()
        reload()
        return .checked
    }

    /// DR-25: fixes apply at once; E3: a line or serving count the owner set is never changed by an answer.
    private func applyCheck(_ checked: CheckedRecipe, to record: RecipeRecord, sent: [RecipeLine],
                            request: RecipeCheckRequest) {
        var lines = record.lines
        var fixes: [RecipeFix] = []
        var fixedText: [Int: (text: String, reason: String)] = [:]
        var addedText: [Int: (text: String, reason: String)] = [:]
        for fix in checked.fixes {
            switch fix {
            case .servings(let before, let after, let reason):
                guard record.servingsSetBy != LineSetBy.owner.rawValue else { continue }
                fixes.append(RecipeFix(kind: .servings, before: before.map { Words.number($0) } ?? "",
                                       after: Words.number(after), reason: reason, servingsBefore: before,
                                       servingsAfter: after))
                record.servings = after
                record.servingsSetBy = LineSetBy.ai.rawValue
            case .lineText(let index, _, let after, let reason):
                fixedText[index] = (after, reason)
            case .lineAdded(let index, let text, let reason):
                addedText[index] = (text, reason)
            }
        }
        if record.servings <= 0, let servings = checked.servings, record.servingsSetBy != LineSetBy.owner.rawValue {
            record.servings = servings
        }
        for (index, answer) in checked.lines.enumerated() {
            if index < sent.count {
                guard let at = lines.firstIndex(where: { $0.id == sent[index].id }), lines[at].setBy != .owner else {
                    continue
                }
                let pageWords = lines[at].text
                let fixed = fixedText[index]
                if let fixed { lines[at].text = fixed.text }
                // The phone's fixed measure wins over the AI's grams (N2, E37), for the fixed words too.
                fill(&lines[at], answer, phoneGrams: fixed.map { Measures.grams(IngredientLine.parse($0.text)) }
                    ?? request.lines[index].phoneGrams)
                if let fixed {
                    fixes.append(RecipeFix(kind: .lineText, lineID: lines[at].id, before: pageWords, after: fixed.text,
                                           reason: fixed.reason,
                                           gramsBefore: gramsForPageWords(pageWords, fixed: lines[at]),
                                           gramsAfter: lines[at].grams))
                }
            } else if let added = addedText[index] {
                var line = RecipeLine(text: added.text, setBy: .ai)
                fill(&line, answer, phoneGrams: Measures.grams(IngredientLine.parse(added.text)))
                lines.append(line)
                fixes.append(RecipeFix(kind: .lineAdded, lineID: line.id, before: "", after: added.text,
                                       reason: added.reason, addedLine: line))
            }
        }
        // N1: corrected page figures, shown "corrected"; an impossible one is "unclear".
        let page = record.pageFigures
        for fix in checked.figureFixes {
            let printed = page.perServing[fix.nutrient]
            fixes.append(RecipeFix(kind: .figure, before: printed.map { Words.amount($0, fix.nutrient) } ?? "unclear",
                                   after: fix.value.map { Words.amount($0, fix.nutrient) } ?? "unclear",
                                   reason: fix.reason, nutrient: fix.nutrient, pageValue: printed,
                                   correctedValue: fix.value))
        }
        record.lines = lines
        record.fixes = fixes
    }

    /// One answer onto a line: its food and grams, converted to the food's state (E55).
    private func fill(_ line: inout RecipeLine, _ answer: CheckedLine, phoneGrams: Double?) {
        line.setBy = .ai
        line.negligible = answer.negligible
        line.unclear = answer.unclear
        line.foodID = answer.choiceID
        line.state = answer.state
        line.reason = answer.reason
        line.grams = nil
        guard !answer.negligible, let stated = phoneGrams ?? answer.grams else { return }
        let parsed = IngredientLine.parse(line.text)
        // E55: the phone's grams are in the state the line states ("400g tin chickpeas, drained": the tin as
        // bought); the AI's grams are in the state it names. A line that says "no need to peel" or "skin on" is
        // eaten whole, whoever gave the grams.
        if let state = parsed.state, phoneGrams != nil || state == .ediblePart {
            line.state = state
        } else if phoneGrams != nil, let whole = Measures.wholeState(parsed) {
            // N20: a counted whole item ("2 onions"): the phone, not the AI, says whether its peel comes off.
            line.state = whole
        }
        if let id = answer.choiceID, let food = food(choiceID: id), case .cofid = food.id {
            // E55, N21: drained only when the line says tin, can or jar.
            let converted = Yields.counted(stated, line: parsed, state: line.state, foodName: food.name).grams
            line.grams = converted
            if abs(converted - stated) > 1 { line.reason += " · counted as \(Words.grams(converted))" }
        } else {
            line.grams = stated
        }
    }

    /// DR-36 (R4): why a line's counted weight differs from the page's, in one word ("drained"); nil when it does not.
    func countedAs(_ line: RecipeLine) -> CountedAs? {
        guard line.counts, let id = line.foodID, let food = food(choiceID: id), case .cofid = food.id else { return nil }
        return Yields.counted(1, line: IngredientLine.parse(line.text), state: line.state, foodName: food.name).how
    }

    /// DR-25: an Undo restores the page's words; the grams follow them when the phone can work them out (a fixed
    /// measure, or the same food in another amount); otherwise the line waits for the owner.
    private func gramsForPageWords(_ page: String, fixed: RecipeLine) -> Double? {
        let before = IngredientLine.parse(page)
        if let stated = Measures.grams(before) {
            // E55, N20, N21: counted as the chosen food counts it, like any other line.
            guard let id = fixed.foodID, let food = food(choiceID: id), case .cofid = food.id else { return stated }
            let state = before.state ?? Measures.wholeState(before) ?? fixed.state
            return Yields.counted(stated, line: before, state: state, foodName: food.name).grams
        }
        let after = IngredientLine.parse(fixed.text)
        guard let fixedGrams = fixed.grams, let old = before.amount, let new = after.amount, new > 0,
              before.unit == after.unit else { return nil }
        return fixedGrams * old / new
    }

    /// E10: a page with no `Recipe` data: the check copied the lines; the phone shortlists; one Haiku request picks a
    /// food and grams for each line.
    private func matchTextLines(_ checked: CheckedRecipe, record: RecipeRecord) async -> Bool {
        let own = myFoods.filter { $0.refKind != "recipe" }.map(\.food)
        // N2 (owner's choice C): a pinch of salt only the method names gets its own line.
        let methodSalt = MethodSalt.line(method: checked.textMethod, ingredients: checked.textLines)
        let parsed = (checked.textLines + (methodSalt.map { [$0] } ?? [])).map(IngredientLine.parse)
        let request = LinePickRequest(lines: parsed.map { line in
            .init(text: line.text,
                  choices: RecipeShortlist.make(for: line, own: own, table: table)
                    .map { AIChoice(id: $0.id.choiceID, name: $0.name) },
                  phoneGrams: Measures.grams(line))
        })
        let result = await gateway.run(.linePick(request)) { (reply: AIReply) -> Result<[CheckedLine], AICheckFailure> in
            guard case .linePick(let answer) = reply else { return .failure(AICheckFailure(.badAnswer, "shape")) }
            return RecipeCheck.check(answer, request: request, end: .complete)
        }
        guard case .success(let answers) = result else { return false }
        var lines: [RecipeLine] = []
        for (index, answer) in answers.enumerated() {
            var line = RecipeLine(text: request.lines[index].text, setBy: .ai)
            fill(&line, answer, phoneGrams: request.lines[index].phoneGrams)
            lines.append(line)
        }
        record.hasRecipeData = false
        if !checked.name.isEmpty { record.name = String(checked.name.prefix(120)) }
        if let servings = checked.servings { record.servings = servings }
        record.method = checked.textMethod
        record.lines = lines
        return true
    }

    /// N12: waiting checks try again when signal returns, up to 3 times in 24 hours; then "Check failed · Retry".
    func retryWaitingRecipes() async {
        for record in recipes where record.state == .notChecked || record.state == .notRead {
            let inWindow = record.firstTryAt.map { now.timeIntervalSince($0) < 24 * 60 * 60 } ?? true
            guard record.checkTries < 3, inWindow else { continue }
            await check(record)
        }
    }

    /// N12: "Check failed · Retry": the owner's tap tries once more.
    func retryCheck(_ record: RecipeRecord) async {
        if record.checkTries >= 3 {
            record.checkTries = 2
            record.firstTryAt = now
        }
        await check(record)
    }

    // MARK: The owner's changes

    /// N2, E3: the owner sets a line's food, grams or "negligible"; an AI answer never changes it again.
    func setLine(_ record: RecipeRecord, _ line: RecipeLine) {
        var changed = line
        changed.setBy = .owner
        changed.unclear = false
        var lines = record.lines
        guard let at = lines.firstIndex(where: { $0.id == line.id }) else { return }
        lines[at] = changed
        record.lines = lines
        saveRecipe(record)
    }

    func setServings(_ record: RecipeRecord, _ servings: Double) {
        guard servings > 0 else { return }
        record.servings = servings
        record.servingsSetBy = LineSetBy.owner.rawValue
        saveRecipe(record)
    }

    /// DR-25: each fix has its own Undo (and the undone fix can be put back).
    func toggleFix(_ record: RecipeRecord, _ fixID: UUID) {
        var fixes = record.fixes
        guard let at = fixes.firstIndex(where: { $0.id == fixID }) else { return }
        var fix = fixes[at]
        fix.undone.toggle()
        var lines = record.lines
        switch fix.kind {
        case .servings:
            record.servings = (fix.undone ? fix.servingsBefore : fix.servingsAfter) ?? record.servings
        case .lineText:
            if let line = lines.firstIndex(where: { $0.id == fix.lineID }) {
                lines[line].text = fix.undone ? fix.before : fix.after
                lines[line].grams = fix.undone ? fix.gramsBefore : fix.gramsAfter
                lines[line].unclear = lines[line].grams == nil && !lines[line].negligible
            }
        case .lineAdded:
            if fix.undone {
                lines.removeAll { $0.id == fix.lineID }
            } else if let line = fix.addedLine, !lines.contains(where: { $0.id == line.id }) {
                lines.append(line)
            }
        case .figure:
            break
        }
        fixes[at] = fix
        record.lines = lines
        record.fixes = fixes
        saveRecipe(record)
    }

    /// N1: "Use page figures", saved on the recipe and undoable.
    func setUsePageFigures(_ record: RecipeRecord, _ on: Bool) {
        record.usePageFigures = on
        saveRecipe(record)
    }

    /// The owner's own tap only (DX15: the app never deletes a recipe by itself).
    func deleteRecipe(_ record: RecipeRecord) {
        removeRecipe(record)
    }

    private func removeRecipe(_ record: RecipeRecord) {
        if let food = savedFood(for: record.ref) { context?.delete(food) }
        context?.delete(record)
        persist()
        reload()
    }

    private func saveRecipe(_ record: RecipeRecord) {
        syncRecipeFood(record)
        persist()
        reload()
    }

    // MARK: Figures and the library food

    func food(choiceID id: String) -> Food? {
        if id.hasPrefix("cofid:") { return table?.food(id: String(id.dropFirst(6)))?.asFood }
        return myFoods.first { $0.food.id.choiceID == id }?.food
    }

    func totals(_ record: RecipeRecord) -> RecipeTotals {
        RecipeTotals(lines: record.lines) { [self] in food(choiceID: $0) }
    }

    /// N1: the figures that count, per serving: worked out, or the page's label values after "Use page figures".
    /// Before the check (E29) only the page's figures exist: "From the page, not checked".
    func perServing(_ record: RecipeRecord) -> Nutrients {
        let page = record.correctedPageFigures
        guard record.state == .checked else {
            return FigureCompare.usingPage(Nutrients(), page: page)
        }
        let worked = totals(record).perServing(max(record.servings, 1))
        return record.usePageFigures ? FigureCompare.usingPage(worked, page: page) : worked
    }

    /// N1, E35: the label values that disagree with the page's.
    func disagreeing(_ record: RecipeRecord) -> [Nutrient] {
        guard record.state == .checked else { return [] }
        let worked = totals(record).perServing(max(record.servings, 1))
        return FigureCompare.disagreeing(worked: worked, page: record.correctedPageFigures)
    }

    /// "More salt than the page says", or nil when nothing differs.
    func figuresDiffer(_ record: RecipeRecord) -> String? {
        let differing = disagreeing(record)
        guard let first = differing.first else { return nil }
        let worked = totals(record).perServing(max(record.servings, 1))[first] ?? 0
        let more = worked > (record.correctedPageFigures.perServing[first] ?? 0)
        return Words.figuresDiffer(differing, more: more)
    }

    func likelyCause(_ record: RecipeRecord) -> FigureCause? {
        let worked = totals(record).perServing(max(record.servings, 1))
        return FigureCompare.likelyCause(disagreeing(record), worked: worked, page: record.correctedPageFigures,
                                         lines: record.lines) { [self] in food(choiceID: $0) }
    }

    /// N2, N12, E29: the Planner and "What do I eat now?" use a recipe only once it is checked and complete.
    func isUsable(_ record: RecipeRecord) -> Bool {
        record.state == .checked && totals(record).complete
    }

    /// A serving's weight: the counted grams, or before the check the phone's fixed measures, or 300 g (a
    /// build choice, so a "From the page, not checked" serving can be logged as estimated, E29).
    func servingGrams(_ record: RecipeRecord) -> Double {
        let servings = max(record.servings, 1)
        if record.state == .checked {
            let grams = totals(record).servingGrams(servings)
            if grams > 0 { return grams }
        }
        let fixed = record.lines.compactMap { Measures.grams(IngredientLine.parse($0.text)) }.reduce(0, +)
        return fixed > 0 ? fixed / servings : 300
    }

    /// The recipe's library food (portion = one serving), kept in step with the recipe. A page with no figures
    /// yet ("Not read yet") has none.
    func syncRecipeFood(_ record: RecipeRecord) {
        let existing = savedFood(for: record.ref)
        guard record.state == .checked || (record.state == .notChecked && !record.pageFigures.isEmpty) else {
            if let existing { context?.delete(existing) }
            return
        }
        let grams = servingGrams(record)
        let serving = perServing(record)
        let food = existing ?? FoodRecord()
        if existing == nil {
            food.refKind = "recipe"
            food.refValue = record.id.uuidString
            food.source = "recipe"
            context?.insert(food)
        }
        food.name = record.name
        food.per100gJSON = NutrientsCoding.encode(Nutrients(serving.values.mapValues { $0 * 100 / grams }))
        food.portionGrams = grams
        food.handsOnMinutes = record.handsOnMinutes
        food.washingUpItems = record.washingUpItems
        food.ingredientsText = record.lines.map(\.text).joined(separator: "\n")
        food.ingredientsKnown = !record.lines.isEmpty
        food.kindRaw = recipeKind(record).rawValue
    }

    /// N3: a recipe counts as oily fish or liver when a serving holds at least 40 g of it (liver: any amount);
    /// build step 4's choice, so a few anchovies do not use a portion.
    private func recipeKind(_ record: RecipeRecord) -> FoodKind {
        var kind: FoodKind = []
        let servings = max(record.servings, 1)
        for line in record.lines where line.counts {
            guard let id = line.foodID, let item = food(choiceID: id), let grams = line.grams else { continue }
            if item.kind.contains(.liver) { kind.insert(.liver) }
            if item.kind.contains(.oilyFish), grams / servings >= 40 { kind.insert(.oilyFish) }
        }
        return kind
    }

    // MARK: Photo (E20, E52)

    func fetchPhoto(_ record: RecipeRecord, from text: String) async {
        guard !launch.isSample, let url = URL(string: text), url.scheme?.lowercased() == "https" else { return }
        guard case .success(let data) = await Downloader.photo(url), let small = RecipePhoto.resized(data) else {
            Self.recipeLog.error("recipe: photo not saved")
            return
        }
        // The copy may have gone meanwhile (E13: no recipe on the page).
        guard recipe(record.id) != nil else { return }
        record.photo = small
        record.photoLink = url.absoluteString
        persist()
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
