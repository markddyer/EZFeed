import EZFeedAI
import Foundation

/// DR-28, DX11: the AI job log on the phone. One JSON line per job try: job, model, tokens, result, time, and for a
/// failure its code, status, request ID, try number and next try. Never page text, typed words, photos or profile
/// details (`AIJobLogEntry` has no field for them). Kept on this phone only, for 400 days, in Application Support.
@MainActor final class AIJobLog {
    private(set) var entries: [AIJobLogEntry] = []
    private let file: URL?
    static let keepDays = 400

    /// `file` nil keeps the log in memory (sample mode and tests).
    init(file: URL?) {
        self.file = file
        guard let file, let text = try? String(contentsOf: file, encoding: .utf8) else { return }
        let decoder = Self.decoder
        entries = text.split(separator: "\n").compactMap { try? decoder.decode(AIJobLogEntry.self, from: Data($0.utf8)) }
    }

    static let standard = URL.applicationSupportDirectory.appending(path: "AI/ai-job-log.jsonl")

    func append(_ entry: AIJobLogEntry) {
        entries.append(entry)
        guard let file else { return }
        let cutoff = entry.at.addingTimeInterval(-Double(Self.keepDays) * 86_400)
        let dropped = entries.count
        entries.removeAll { $0.at < cutoff }
        let encoder = Self.encoder
        if dropped != entries.count {
            let lines = entries.compactMap { try? encoder.encode($0) }.map { String(decoding: $0, as: UTF8.self) }
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data((lines.joined(separator: "\n") + "\n").utf8).write(to: file, options: .atomic)
            return
        }
        guard let line = try? encoder.encode(entry) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let handle = try? FileHandle(forWritingTo: file) {
            handle.seekToEndOfFile()
            handle.write(line + Data("\n".utf8))
            try? handle.close()
        } else {
            try? (line + Data("\n".utf8)).write(to: file)
        }
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
