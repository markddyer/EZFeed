import Foundation

/// E14: a page shared from Safari. The share extension saves the link and the page as Safari showed it into the App
/// Group's "Shared pages" folder; the app reads and checks it at its next open. Used by both the app and the
/// extension. No AI runs in the extension.
struct SharedPage: Codable {
    var link: String
    /// The page's HTML, or nil when Safari gave none (the app then downloads it, E14).
    var html: String?
    var savedAt: Date

    static let folderName = "Shared pages"

    /// The folder in the App Group named by the build's `EZFeedAppGroup` setting.
    static func folder() -> URL? {
        let group = Bundle.main.object(forInfoDictionaryKey: "EZFeedAppGroup") as? String ?? ""
        guard !group.isEmpty,
              let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
        else { return nil }
        let folder = root.appending(path: folderName, directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Saves one shared page; the file name sorts by time.
    static func save(_ page: SharedPage, in folder: URL) throws {
        let name = "\(Int(page.savedAt.timeIntervalSince1970 * 1000))-\(UUID().uuidString).json"
        try JSONEncoder().encode(page).write(to: folder.appending(path: name), options: [.atomic, .completeFileProtection])
    }

    static func waiting(in folder: URL) -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}
