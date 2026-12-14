import CryptoKit
import EZFeedAI
import EZFeedRules
import Foundation
import SwiftData

/// What this phone remembers about the hunt between opens. In Application Support on this phone only.
struct HuntMemory: Codable, Equatable {
    /// Nil: the hunt is off.
    var turnedOnAt: Date?
    /// DR-26: paused at the service while the targets are off.
    var paused = false
    /// A digest of the last message sent, so an unchanged one is not sent again.
    var sent = ""
    /// E17: the Sunday being read, and the reads that failed.
    var week: Date?
    var tries = 0
    /// E17, N12: the Sunday that gave nothing: "No new ideas this week."
    var emptyWeek: Date?
    /// The last run read: its cost is in the AI job log.
    var loggedRun = ""
}

/// The hunt's parts held by `AppModel`.
struct HuntState {
    var key: any HuntKeyStore
    var send: HuntService.Send
    /// Downloads a recipe's page, as "Copy" does.
    var page: @Sendable (URL) async -> Result<String, DownloadProblem>
    var deployment: String?
    /// Nil: nothing is written (sample mode and tests).
    var file: URL?
    var memory = HuntMemory()
    /// What went wrong at the last request, for Me > Weekly hunt.
    var problem: HuntProblem?
    var busy = false
    /// N17: the phone's own reading of BBC Good Food (`SiteIdeasReader.swift`). It never reads in sample mode.
    var site = SiteMemory()
    var siteFile: URL?
    var readsSite = false
    var siteBusy = false
    /// The wait between two pages of one site.
    var wait: @Sendable () async -> Void = {}

    static let standard = URL.applicationSupportDirectory.appending(path: "AI/hunt.json")

    static func live() -> HuntState {
        var state = HuntState(key: KeychainHuntKey(), send: HuntService.live, page: { await Downloader.page($0) },
                              deployment: HuntService.deployment, file: standard)
        if let data = try? Data(contentsOf: standard), let memory = try? JSONDecoder().decode(HuntMemory.self, from: data) {
            state.memory = memory
        }
        state.siteFile = siteStandard
        state.readsSite = true
        state.wait = { try? await Task.sleep(for: .seconds(1)) }
        if let data = try? Data(contentsOf: siteStandard),
           let memory = try? JSONDecoder().decode(SiteMemory.self, from: data) {
            state.site = memory
        }
        return state
    }

    func save() {
        guard let file, let data = try? JSONEncoder().encode(memory) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }
}

/// "New this week" (DR-4, DR-8).
struct NewThisWeek: Equatable {
    var ideas: [HuntIdea]
    /// DR-10: "First ideas Sunday."
    var first: Bool
    /// N12, E17: "No new ideas this week." under last week's list.
    var nothingNew: Bool
}

extension HuntRecord {
    var ideas: [HuntIdea] {
        get { (try? JSONDecoder().decode([HuntIdea].self, from: ideasJSON)) ?? [] }
        set { ideasJSON = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }
}

/// Part 9, N13, ENG-T18: the phone's half of the weekly hunt. Anthropic's service looks for recipes every Sunday at
/// 16:00, also with the phone off. At an app open the phone reads the list, hides what it has seen, and sends the
/// food rules back. Nothing here starts a copy: that is the owner's tap (E19).
extension AppModel {
    var huntOn: Bool { hunt.memory.turnedOnAt != nil }

    /// Nil: nothing to show (the hunt and BBC Good Food are off, or paused with the targets, DR-26).
    var newThisWeek: NewThisWeek? {
        guard targetsOff == nil, huntOn || siteIdeasOn else { return nil }
        // E5: a word put on a list since Sunday hides an idea at once.
        let hunted = huntOn ? huntRuns.first?.ideas.filter { !hides($0) } ?? [] : []
        // N17: the phone's own BBC Good Food ideas, one site after another with the hunt's.
        let site = siteIdeasOn ? siteRuns.first?.ideas.filter { !hides($0) } ?? [] : []
        let ideas = SiteIdeas.mixed(hunt: hunted, site: site)
        // With the hunt off there is no Sunday to wait for: no ideas, no section.
        guard huntOn || !ideas.isEmpty else { return nil }
        let week = HuntWeek.newest(now: now)
        let newFromSite = !site.isEmpty && (siteRuns.first?.startedAt ?? .distantPast) >= week
        let nothing = huntOn && !newFromSite && (hunt.memory.emptyWeek.map { $0 >= week } ?? false)
        return NewThisWeek(ideas: ideas, first: huntOn && huntRuns.isEmpty && site.isEmpty && !nothing,
                           nothingNew: nothing)
    }

    /// N17: the hunt's own runs. A record whose run ID starts "site:" holds the phone's BBC Good Food ideas, so the
    /// hunt's timing never reads it.
    var huntRuns: [HuntRecord] { huntRecords.filter { !$0.runID.hasPrefix(SiteIdeas.runPrefix) } }
    var siteRuns: [HuntRecord] { huntRecords.filter { $0.runID.hasPrefix(SiteIdeas.runPrefix) } }

    /// E5: a "never" food anywhere; a "not keen on" food only as a main ingredient. Both are checked against what the
    /// hunt says and against the page's own ingredients, because the hunt can miss one.
    func hides(_ idea: HuntIdea) -> Bool {
        let lines = idea.ingredients ?? []
        return neverList.blocks((idea.texts + lines).joined(separator: ", ")) || dislikeList.names(idea.texts)
            || dislikeList.isMain(in: lines, servings: idea.servings)
    }

    /// N13: every link suggested or copied.
    var seenLinks: [String] { links(in: huntRecords) }

    private func links(in records: [HuntRecord]) -> [String] {
        let suggested = records.reversed().flatMap(\.ideas).map(\.link)
        return Array((recipes.map(\.link) + suggested).reduce(into: [String]()) { links, link in
            if !link.isEmpty, !links.contains(link) { links.append(link) }
        })
    }

    /// N10: the food rules and the seen links, nothing else. N17: the phone's own BBC Good Food ideas are not sent:
    /// the hunt cannot read that site, so it cannot offer them.
    var huntMessage: String {
        let likes = myFoods.filter(\.liked).map { Words.short($0.shownName).lowercased() }
            .reduce(into: [String]()) { names, name in if !names.contains(name) { names.append(name) } }
        return Hunt.message(likes: likes, never: neverList.words, dislikes: dislikeList.words, seen: links(in: huntRuns))
    }

    private func huntService(key: String) -> HuntService? {
        hunt.deployment.map { HuntService(deployment: $0, key: key, send: hunt.send) }
    }

    // MARK: On and off (the owner's taps in Me > Weekly hunt)

    /// The key is kept only after the service accepts it. Nil: it worked.
    func turnOnHunt(key typed: String) async -> HuntProblem? {
        let key = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !hunt.busy else { return .failed(0) }
        guard key.hasPrefix("sk-ant-"), let service = huntService(key: key) else { return .badKey }
        hunt.busy = true
        defer { hunt.busy = false }
        do {
            try await service.check()
            let message = huntMessage
            try await service.update(message: message)
            guard hunt.key.save(key) else { return .failed(0) }
            if targetsOff == nil {
                do { try await service.unpause() } catch {
                    hunt.key.delete()
                    throw error
                }
            }
            // N13: a new key while the hunt is on keeps its start, so a Sunday that is ready is still read.
            if !huntOn { hunt.memory = HuntMemory(turnedOnAt: now, loggedRun: hunt.memory.loggedRun) }
            hunt.memory.paused = targetsOff != nil
            hunt.memory.sent = Self.digest(message)
            hunt.problem = nil
            hunt.save()
            return nil
        } catch {
            return error as? HuntProblem ?? .failed(0)
        }
    }

    /// The service is paused first, so it cannot go on costing money with the hunt off here. With a key it no longer
    /// accepts, the phone cannot pause it: the key goes, and the page says where to turn it off.
    func turnOffHunt() async -> HuntProblem? {
        guard !hunt.busy else { return .failed(0) }
        hunt.busy = true
        defer { hunt.busy = false }
        var problem: HuntProblem?
        if let key = hunt.key.read(), let service = huntService(key: key) {
            do { try await service.pause() } catch {
                let found = error as? HuntProblem ?? .failed(0)
                guard found == .badKey else { return found }
                problem = found
            }
        } else {
            problem = .badKey
        }
        hunt.key.delete()
        hunt.memory = HuntMemory(loggedRun: hunt.memory.loggedRun)
        hunt.problem = nil
        hunt.save()
        return problem
    }

    // MARK: Each app open

    /// Reads the newest hunt's ideas, then sends the food rules if they changed. Also runs after a change to
    /// the "never" list or a like (N13).
    func huntIfDue() async {
        guard storeState == .open, huntOn, !hunt.busy else { return }
        guard let key = hunt.key.read(), let service = huntService(key: key) else {
            // A restored phone has no key (it never leaves the phone it was typed on).
            hunt.problem = .badKey
            return
        }
        hunt.busy = true
        defer {
            hunt.busy = false
            hunt.save()
        }
        hunt.problem = nil
        do {
            // DR-26: no targets, no hunt.
            if targetsOff != nil {
                if !hunt.memory.paused {
                    try await service.pause()
                    hunt.memory.paused = true
                }
                return
            }
            await readHunt(service)
            let message = huntMessage
            if Self.digest(message) != hunt.memory.sent {
                try await service.update(message: message)
                hunt.memory.sent = Self.digest(message)
            }
            if hunt.memory.paused {
                try await service.unpause()
                hunt.memory.paused = false
            }
        } catch {
            hunt.problem = error as? HuntProblem ?? .failed(0)
        }
    }

    /// N13: tell the hunt about a new like, "never" or "not keen on" word now, not at the next open.
    func huntRulesChanged() {
        guard huntOn else { return }
        Task { await huntIfDue() }
    }

    /// E17: when Sunday's hunt is due, a fault is a try, and 4 tries end the week. At any other open the phone asks for
    /// a hunt started by hand (`tools/hunt/hunt.py run`) since it was turned on; a fault there is no failed week.
    private func readHunt(_ service: HuntService) async {
        guard let on = hunt.memory.turnedOnAt else { return }
        let sunday = HuntWeek.newest(now: now)
        let shown = huntRuns.first?.startedAt ?? .distantPast
        let due = on < sunday && hunt.memory.emptyWeek != sunday && shown < sunday
        do {
            let runs = try await service.runs().filter {
                due ? $0.startedAt >= sunday
                    : $0.startedAt > max(on, shown) && $0.session != nil && $0.id != hunt.memory.loggedRun
            }
            // No run: it was paused, or the service missed it. It may still come, so this counts as one try.
            guard let run = runs.max(by: { $0.startedAt < $1.startedAt }) else {
                if due { huntFailed(sunday, reason: "no run") }
                return
            }
            // N12: a run that never started: next week's run is the next try.
            guard let id = run.session else {
                huntFailed(sunday, reason: "run not started")
                hunt.memory.emptyWeek = sunday
                return
            }
            let session = try await service.session(id)
            if session.working, now.timeIntervalSince(run.startedAt) < HuntWeek.longest { return }
            var answer: HuntAnswer?
            do { answer = try await service.answer(id) } catch HuntProblem.failed(0) {}
            let seen = Set(seenLinks)
            let new = answer.map(HuntCheck.ideas(in:))?.filter { !seen.contains($0.link) && !hides($0) } ?? []
            let pages = await Self.readPages(new, page: hunt.page)
            // N12: the signal went between the answer and the pages: all of it is asked again.
            if pages.read.isEmpty, pages.noSignal { throw HuntProblem.noSignal }
            // An answer is here, readable or not: the run's cost is logged once. Any other fault is asked again.
            logHunt(run, session)
            guard answer != nil, new.isEmpty || !pages.read.isEmpty else { throw HuntProblem.failed(0) }
            keep(pages.read, run: run, sunday: due ? sunday : nil)
        } catch {
            let problem = error as? HuntProblem ?? .failed(0)
            // No signal is not a try (N12). Nor is a key that stopped working: the owner is told, and once a new key is
            // in, the same Sunday is read.
            if due || problem == .badKey { hunt.problem = problem }
            if due, problem != .noSignal, problem != .badKey { huntFailed(sunday, reason: Self.reason(problem)) }
        }
    }

    /// Owner, 11 December 2026: the phone reads each new idea's page for its real ingredients, with no AI. An idea whose
    /// page it cannot read is left out. Ordinary page downloads (N10, E20), in the hunt's order.
    static func readPages(_ ideas: [HuntIdea], page: @escaping @Sendable (URL) async -> Result<String, DownloadProblem>)
        async -> (read: [HuntIdea], noSignal: Bool) {
        await withTaskGroup(of: (Int, HuntIdea?, Bool).self) { group in
            for (index, idea) in ideas.enumerated() {
                guard let link = URL(string: idea.link) else { continue }
                group.addTask {
                    switch await page(link) {
                    case .success(let html): (index, idea.reading(html: html), false)
                    case .failure(let problem): (index, nil, problem == .noSignal)
                    }
                }
            }
            var found: [Int: HuntIdea] = [:]
            var noSignal = false
            for await (index, idea, offline) in group {
                found[index] = idea
                if offline { noSignal = true }
            }
            return (found.sorted { $0.key < $1.key }.map(\.value), noSignal)
        }
    }

    /// Owner, 11 December 2026: a look at an idea before "Copy". The page was read with the hunt; an older idea's page
    /// is read now, once, and kept. Nothing is copied and no AI is used.
    func preview(_ idea: HuntIdea) async -> Result<PageRecipe, DownloadProblem> {
        if let page = idea.page { return .success(page) }
        guard let link = URL(string: idea.link) else { return .failure(.notFound) }
        switch await hunt.page(link) {
        case .failure(let problem): return .failure(problem)
        case .success(let html):
            guard let read = idea.reading(html: html), let page = read.page else { return .failure(.notHTML) }
            if let record = huntRecords.first(where: { $0.ideas.contains { $0.link == idea.link } }) {
                record.ideas = record.ideas.map { $0.link == idea.link ? read : $0 }
                persist()
                reload()
            }
            return .success(page)
        }
    }

    /// Owner, 11 December 2026: a new idea shows its own photo from its page, not a made picture. Read once, then kept
    /// in the phone's cache folder (`IdeaPhotos`): not in iCloud, and iOS may clear it. Nil when the page has no photo.
    func ideaPhoto(_ idea: HuntIdea) async -> Data? {
        if let kept = IdeaPhotos.kept(idea.link) { return kept }
        #if EZFEED_DEV
        if launch.isSample { return SamplePhotos.dish(idea.link) }
        #endif
        guard !launch.isSample, case .success(let page) = await preview(idea), let data = await previewPhoto(page),
              let small = RecipePhoto.resized(data, longEdge: IdeaPhotos.longEdge) else { return nil }
        IdeaPhotos.keep(small, for: idea.link)
        return small
    }

    /// The page's photo for the preview.
    func previewPhoto(_ page: PageRecipe) async -> Data? {
        guard !launch.isSample, let link = page.imageLinks.first.flatMap(URL.init(string:)),
              case .success(let data) = await Downloader.photo(link) else { return nil }
        return RecipePhoto.resized(data)
    }

    /// DR-28: the run's own cost, once.
    private func logHunt(_ run: HuntWire.Run, _ session: HuntWire.Session) {
        guard hunt.memory.loggedRun != run.id else { return }
        hunt.memory.loggedRun = run.id
        gateway.log.append(AIJobLogEntry(job: .hunt, model: AIModels.model(for: AIJob.hunt.tier).id,
                                         tokensIn: session.tokensIn, tokensOut: session.tokensOut, at: now,
                                         dollars: session.dollars))
    }

    /// N13: hides links seen before and foods on the owner's two lists, and keeps about 5. The ones not kept were never
    /// shown, so a later hunt may offer them again. No Sunday: a hunt started by hand.
    private func keep(_ found: [HuntIdea], run: HuntWire.Run, sunday: Date?) {
        let seen = Set(seenLinks)
        let new = found.filter { !seen.contains($0.link) && !hides($0) }
        guard !new.isEmpty else {
            if let sunday { hunt.memory.emptyWeek = sunday }
            return
        }
        let record = HuntRecord()
        record.runID = run.id
        record.startedAt = run.startedAt
        record.ideas = Array(new.prefix(Hunt.shown))
        context?.insert(record)
        hunt.memory.tries = 0
        hunt.memory.emptyWeek = nil
        persist()
        reload()
    }

    /// E17: last week's list stays; after the first read and 3 more opens: "No new ideas this week."
    private func huntFailed(_ sunday: Date, reason: String) {
        if hunt.memory.week != sunday {
            hunt.memory.week = sunday
            hunt.memory.tries = 0
        }
        hunt.memory.tries += 1
        if hunt.memory.tries >= HuntWeek.tries { hunt.memory.emptyWeek = sunday }
        gateway.log.append(AIJobLogEntry(job: .hunt, model: AIModels.model(for: AIJob.hunt.tier).id,
                                         failure: AIFailure(code: .badAnswer, reason: reason), at: now,
                                         tryNumber: hunt.memory.tries, tryLimit: HuntWeek.tries))
    }

    private static func reason(_ problem: HuntProblem) -> String {
        switch problem {
        case .noSignal: "no signal"
        case .badKey: "key not accepted"
        case .failed(0): "not readable"
        case .failed(let status): "status \(status)"
        }
    }

    static func digest(_ message: String) -> String {
        SHA256.hash(data: Data(message.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// The new ideas' photos, kept on the phone only: the cache folder, never iCloud (E26) or the store. iOS may clear it;
/// a photo is then read again.
enum IdeaPhotos {
    /// Enough for a card across the open phone's half.
    static let longEdge = 900
    static var folder: URL { URL.cachesDirectory.appending(path: "IdeaPhotos") }

    static func kept(_ link: String) -> Data? { try? Data(contentsOf: file(link)) }

    static func keep(_ data: Data, for link: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file(link), options: .atomic)
    }

    private static func file(_ link: String) -> URL {
        let name = SHA256.hash(data: Data(link.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        return folder.appending(path: name + ".jpg")
    }
}
