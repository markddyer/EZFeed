import Foundation

/// EZFeedDev's own log file (DX12, DX-T5): one line per event, a fixed code and whole numbers only, so no food name,
/// weight or other personal detail can ever be written. Files older than 7 days are deleted. The real EZFeed writes
/// nothing: the code below is not in it.
///
/// Copy the log from the simulator:
///   cp "$(xcrun simctl get_app_container booted com.tracker.ezfeed.dev data)/Library/Application Support/DevLog/"*.log .
enum DevLog {
    enum Code: String, Sendable {
        case storeOpenFailed = "STORE_OPEN_FAILED"
        case storeOpened = "STORE_OPENED"
        case cofidLoaded = "COFID_LOADED"
        case healthRead = "HEALTH_READ"
        case logged = "LOGGED"
        /// E18: how long the week's plan took, with how many foods and days.
        case weekPlanned = "WEEK_PLANNED"
        /// E14: what became of a page shared from Safari, with its size (0: Safari gave only the link).
        case sharedCopied = "SHARED_COPIED"
        case sharedExisting = "SHARED_EXISTING"
        case sharedNoRecipe = "SHARED_NO_RECIPE"
        case sharedBlocked = "SHARED_BLOCKED"
        case sharedWaits = "SHARED_WAITS"
        case sharedNotReadable = "SHARED_NOT_READABLE"
        case sharedBroken = "SHARED_BROKEN"
        case sharedNoFolder = "SHARED_NO_FOLDER"
    }

    /// The only names a number can have: no free text, so no food name can be written (DX-T5).
    enum Key: String, Sendable {
        case ms, foods, days, kb
    }

    /// - Parameter numbers: whole numbers only (counts, milliseconds); never amounts of food.
    static func event(_ code: Code, _ numbers: KeyValuePairs<Key, Int> = [:]) {
        #if EZFEED_DEV
        write(code, numbers, now: Date(), folder: folder)
        #endif
    }

    /// DX12: an "ai:" line from the AI job log (`AIJobLogEntry.line`): job, model, token counts, code, status,
    /// request ID and try times only. That type has no field for words, photos or profile details.
    static func ai(_ line: String) {
        #if EZFEED_DEV
        guard line.hasPrefix("ai: ") else { return }
        writeLine("EZFEEDDEV \(Date().formatted(.iso8601)) \(line)", now: Date(), folder: folder)
        #endif
    }

    #if EZFEED_DEV
    static let folder = URL.applicationSupportDirectory.appending(path: "DevLog")
    static let keepDays = 7
    private static let lock = NSLock()

    static func line(_ code: Code, _ numbers: KeyValuePairs<Key, Int>, now: Date) -> String {
        let time = now.formatted(.iso8601)
        let fields = numbers.map { "\($0.key.rawValue)=\($0.value)" }.joined(separator: " ")
        return "EZFEEDDEV \(time) \(code.rawValue)" + (fields.isEmpty ? "" : " " + fields)
    }

    static func write(_ code: Code, _ numbers: KeyValuePairs<Key, Int>, now: Date, folder: URL) {
        writeLine(line(code, numbers, now: now), now: now, folder: folder)
    }

    static func writeLine(_ text: String, now: Date, folder: URL) {
        lock.lock()
        defer { lock.unlock() }
        let manager = FileManager.default
        try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let day = now.formatted(.iso8601.year().month().day())
        let file = folder.appending(path: "ezfeed-dev-\(day).log")
        let data = Data((text + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: file) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: file)
        }
        // Keep 7 days.
        let cutoff = now.addingTimeInterval(-Double(keepDays) * 86_400)
        for old in (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        where old.lastPathComponent.hasPrefix("ezfeed-dev-") {
            let modified = (try? old.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let modified, modified < cutoff { try? manager.removeItem(at: old) }
        }
    }
    #endif
}
