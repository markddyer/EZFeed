import EZFeedAI
import EZFeedRules
import Foundation
import SwiftData

/// N17: what this phone remembers about its own reading of BBC Good Food. In Application Support on this phone only.
struct SiteMemory: Codable, Equatable {
    /// Me > Weekly recipes > "BBC Good Food": on until the owner turns it off.
    var off: Bool?
    /// E17's count: the hunt week being read, and the reads that failed.
    var week: Date?
    var tries: Int?
    /// The hunt week that is read: its ideas are kept, or it had none.
    var done: Date?
    /// Pages that gave no idea (no recipe data, or a food on the owner's lists): not read again.
    var skipped: [String]?

    static let skippedKept = 300
}

extension HuntState {
    static let siteStandard = URL.applicationSupportDirectory.appending(path: "AI/site-ideas.json")

    func saveSite() {
        guard let siteFile, let data = try? JSONEncoder().encode(site) else { return }
        try? FileManager.default.createDirectory(at: siteFile.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? data.write(to: siteFile, options: .atomic)
    }
}

/// N17 (R1, the owner's choice A, 14 December 2026): the phone finds ideas on BBC Good Food, which the weekly hunt
/// cannot read. Once in each hunt week, at an app open: the site's three lists of easy meals, then at most 12 recipe
/// pages, one at a time. No AI, no key, no cost; nothing about the owner is sent. Nothing here starts a copy: that is
/// the owner's tap (E19).
extension AppModel {
    var siteIdeasOn: Bool { hunt.site.off != true }

    /// The owner's switch. Turned off, the ideas go from "New this week"; nothing is deleted (DX15).
    func setSiteIdeas(on: Bool) {
        hunt.site.off = on ? nil : true
        hunt.saveSite()
        if on { Task { await siteIdeasIfDue() } }
    }

    func siteIdeasIfDue() async {
        // DR-26: no targets, no ideas.
        guard storeState == .open, hunt.readsSite, siteIdeasOn, targetsOff == nil, !hunt.siteBusy else { return }
        let week = HuntWeek.newest(now: now)
        guard hunt.site.done != week else { return }
        if hunt.site.week != week {
            hunt.site.week = week
            hunt.site.tries = 0
        }
        // E17's count: 4 tries end the week.
        guard (hunt.site.tries ?? 0) < HuntWeek.tries else { return }
        // The owner's other phone has read this week.
        let runID = SiteIdeas.runID(week: week)
        guard !huntRecords.contains(where: { $0.runID == runID }) else {
            hunt.site.done = week
            hunt.saveSite()
            return
        }
        hunt.siteBusy = true
        defer {
            hunt.siteBusy = false
            hunt.saveSite()
        }

        var lists: [[String]] = []
        for (index, list) in SiteIdeas.lists.enumerated() {
            if index > 0 { await hunt.wait() }
            switch await hunt.page(list) {
            case .success(let html): lists.append(SiteIdeas.recipeLinks(inHTML: html, page: list))
            // N12: no signal is not a try.
            case .failure(.noSignal): return
            case .failure: break
            }
        }
        guard lists.contains(where: { !$0.isEmpty }) else {
            hunt.site.tries = (hunt.site.tries ?? 0) + 1
            return
        }

        var found: [HuntIdea] = []
        var skipped = hunt.site.skipped ?? []
        var refused = 0
        for link in SiteIdeas.toRead(lists: lists, seen: Set(seenLinks + skipped)) {
            guard let page = URL(string: link) else { continue }
            await hunt.wait()
            switch await hunt.page(page) {
            case .success(let html):
                if let idea = SiteIdeas.idea(link: link, html: html), !hides(idea) {
                    found.append(idea)
                } else {
                    skipped.append(link)
                }
            case .failure(.noSignal): return
            case .failure: refused += 1
            }
        }
        hunt.site.skipped = Array(skipped.suffix(SiteMemory.skippedKept))
        // Every page refused: the next open tries again.
        if found.isEmpty, refused > 0 {
            hunt.site.tries = (hunt.site.tries ?? 0) + 1
            return
        }
        // The owner turned it off while the pages came.
        guard siteIdeasOn else { return }
        hunt.site.done = week
        let kept = SiteIdeas.easiest(found)
        guard !kept.isEmpty else { return }
        let record = HuntRecord()
        record.runID = runID
        record.startedAt = week
        record.ideas = kept
        context?.insert(record)
        persist()
        reload()
    }
}
