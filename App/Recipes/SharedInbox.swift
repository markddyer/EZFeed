import Foundation
import os

extension AppModel {
    private static let inboxLog = Logger(subsystem: "EZFeed", category: "recipe")

    /// E14: pages shared from Safari, copied at the next open (the Share tap is the owner's tap, E19). A file is
    /// removed once its copy is saved or it can never become one; a page that waits for signal stays for the next
    /// open. A page that made no recipe leaves a note in the Food tab with its message. Sample mode reads no shared
    /// folder unless a test gives one.
    func importSharedPages(in given: URL? = nil) async {
        guard storeState == .open, !importingShared,
              let folder = given ?? (launch.isSample ? nil : SharedPage.folder()) else { return }
        importingShared = true
        defer { importingShared = false }
        for file in SharedPage.waiting(in: folder) {
            guard let data = try? Data(contentsOf: file), let page = try? JSONDecoder().decode(SharedPage.self, from: data)
            else {
                Self.inboxLog.error("recipe: shared page unreadable, removed")
                try? FileManager.default.removeItem(at: file)
                continue
            }
            switch await copyRecipe(link: page.link, page: page.html) {
            case .copied, .existing:
                try? FileManager.default.removeItem(at: file)
            case .failed(.noSignal):
                Self.inboxLog.info("recipe: shared page waits for signal")
            case .failed(let problem):
                try? FileManager.default.removeItem(at: file)
                copyNotes.append(CopyNote(link: page.link, problem: problem))
            }
        }
    }
}
