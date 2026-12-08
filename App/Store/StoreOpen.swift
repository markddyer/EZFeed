import Foundation
import os
import SwiftData

/// Opens the store (ENG-T9, DX15). If it cannot be opened, the app shows "Can't open your data. Nothing deleted.",
/// logs `STORE_OPEN_FAILED`, and leaves the store file exactly as it was: the owner's data is never deleted or reset
/// automatically.
enum StoreOpen {
    enum Outcome {
        case opened(ModelContainer)
        case failed
    }

    private static let logger = Logger(subsystem: "com.tracker.ezfeed", category: "store")

    /// In the App Group folder, so the share extension can reach it (E14); Application Support if that is missing.
    static func defaultURL() -> URL {
        let group = Bundle.main.object(forInfoDictionaryKey: "EZFeedAppGroup") as? String ?? ""
        let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
            ?? URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: "EZFeed.store")
    }

    /// The real store, synced through iCloud when the build has the iCloud entitlement (E28).
    static func open(at url: URL, iCloud: Bool = true) -> Outcome {
        let schema = Schema(StoreSchema.models)
        let configuration = ModelConfiguration(
            "EZFeed", schema: schema, url: url, cloudKitDatabase: iCloud ? .automatic : .none)
        do {
            return .opened(try ModelContainer(for: schema, configurations: [configuration]))
        } catch {
            logger.error("STORE_OPEN_FAILED: \(String(describing: type(of: error)), privacy: .public)")
            DevLog.event(.storeOpenFailed)
            return .failed
        }
    }

    /// Sample mode and tests: nothing is written to disk and nothing syncs.
    static func inMemory() throws -> ModelContainer {
        let schema = Schema(StoreSchema.models)
        let configuration = ModelConfiguration(
            "EZFeedMemory", schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
