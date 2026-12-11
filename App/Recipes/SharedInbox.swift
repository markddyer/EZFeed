import Foundation
import os

extension AppModel {
    private static let inboxLog = Logger(subsystem: "EZFeed", category: "recipe")

    /// E14: pages shared from Safari, copied at the next open, or at once when the app is already on screen (the Share
    /// tap is the owner's tap, E19). A file is removed once its copy is saved or it can never become one; a page that
    /// waits for signal, or that cannot be read yet, stays for the next open. A page that made no recipe leaves a note
    /// in the Food tab with its message. Sample mode reads no shared folder unless a test gives one.
    func importSharedPages(in given: URL? = nil) async {
        guard storeState == .open, !importingShared else { return }
        guard let folder = given ?? (launch.isSample ? nil : SharedPage.folder()) else {
            if !launch.isSample { DevLog.event(.sharedNoFolder) }
            return
        }
        importingShared = true
        defer { importingShared = false }
        var done: Set<String> = []
        // A page can arrive while another is checked, so the folder is read again until nothing in it is new.
        while let file = SharedPage.waiting(in: folder).first(where: { !done.contains($0.lastPathComponent) }) {
            done.insert(file.lastPathComponent)
            await importSharedPage(file)
        }
    }

    private func importSharedPage(_ file: URL) async {
        guard let data = try? Data(contentsOf: file) else {
            // The phone is locked (the app can wake then), so the file cannot be read yet. It is never removed here.
            Self.inboxLog.info("recipe: shared page not readable yet")
            DevLog.event(.sharedNotReadable)
            return
        }
        guard let page = try? JSONDecoder().decode(SharedPage.self, from: data) else {
            Self.inboxLog.error("recipe: shared page is not a page, removed")
            DevLog.event(.sharedBroken)
            try? FileManager.default.removeItem(at: file)
            return
        }
        // 0 KB: Safari gave only the link, so the app downloads the page itself.
        let size = (page.html?.utf8.count ?? 0) / 1_000
        switch await copyRecipe(link: page.link, page: page.html) {
        case .copied:
            DevLog.event(.sharedCopied, [.kb: size])
            try? FileManager.default.removeItem(at: file)
        case .existing:
            DevLog.event(.sharedExisting, [.kb: size])
            try? FileManager.default.removeItem(at: file)
        case .failed(.noSignal):
            Self.inboxLog.info("recipe: shared page waits for signal")
            DevLog.event(.sharedWaits, [.kb: size])
        case .failed(let problem):
            DevLog.event(problem == .noRecipe ? .sharedNoRecipe : .sharedBlocked, [.kb: size])
            try? FileManager.default.removeItem(at: file)
            copyNotes.append(CopyNote(link: page.link, problem: problem))
        }
    }

    /// The notes of shared pages that made no recipe, kept until the owner closes them. On this phone only.
    static let copyNotesFile = URL.applicationSupportDirectory.appending(path: "AI/copy-notes.json")

    static func loadCopyNotes(_ file: URL = copyNotesFile) -> [CopyNote] {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([CopyNote].self, from: $0) } ?? []
    }

    static func saveCopyNotes(_ notes: [CopyNote], to file: URL = copyNotesFile) {
        guard let data = try? JSONEncoder().encode(notes) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }
}

/// Owner, 11 December 2026: with Safari and EZFeed side by side on the open Duo, EZFeed never leaves the screen, so it
/// never "opens" again. This tells it when the share extension puts a page in the folder.
final class SharedFolderWatch {
    private let source: any DispatchSourceFileSystemObject

    init?(_ folder: URL, changed: @escaping @Sendable () -> Void) {
        let handle = open(folder.path(percentEncoded: false), O_EVTONLY)
        guard handle >= 0 else { return nil }
        source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: handle, eventMask: .write, queue: .global())
        source.setEventHandler(handler: changed)
        source.setCancelHandler { close(handle) }
        source.activate()
    }

    deinit { source.cancel() }
}
