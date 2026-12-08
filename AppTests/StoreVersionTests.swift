import Foundation
import SwiftData
import Testing
@testable import EZFeedDev

/// DX-T10, DX18: a store filled by a newer build (one field added, E26) and then opened by the build before it, as
/// after a TestFlight rollback. Two versions of one made-up record stand in for the two builds. The result goes into
/// the rollback steps in CLAUDE.md.
enum ProbeV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [Probe.self] }

    @Model final class Probe {
        var name: String = ""
        init(name: String) { self.name = name }
    }
}

enum ProbeV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 1, 0)
    static var models: [any PersistentModel.Type] { [Probe.self] }

    @Model final class Probe {
        var name: String = ""
        /// The field the newer build added.
        var grams: Double = 0
        init(name: String, grams: Double) {
            self.name = name
            self.grams = grams
        }
    }
}

struct StoreVersionTests {
    func folder() throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "version-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    func container(_ schema: Schema, at url: URL) throws -> ModelContainer {
        try ModelContainer(for: schema, configurations: [
            ModelConfiguration("Probe", schema: schema, url: url, cloudKitDatabase: .none),
        ])
    }

    @Test @MainActor func dx18_oneVersionUpKeepsTheData() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Probe.store")
        do {
            let old = try container(Schema(versionedSchema: ProbeV1.self), at: url)
            old.mainContext.insert(ProbeV1.Probe(name: "Made-up toast"))
            try old.mainContext.save()
        }
        let new = try container(Schema(versionedSchema: ProbeV2.self), at: url)
        let rows = try new.mainContext.fetch(FetchDescriptor<ProbeV2.Probe>())
        #expect(rows.map(\.name) == ["Made-up toast"])
        #expect(rows.first?.grams == 0)
    }

    /// The rollback case. Result on 8 December 2026 (iOS 27.1 simulator): the older build OPENS the newer store and
    /// keeps every field it knows, but the store is moved down to its version, so the values in the added field are
    /// lost: they come back as the default when the newer build returns. CLAUDE.md's rollback steps say so. If this
    /// test starts failing, Apple changed the behaviour: re-read the result and update the rollback steps.
    @Test @MainActor func dx18_oneVersionDownKeepsOldFieldsButLosesTheAddedOne() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Probe.store")
        do {
            let new = try container(Schema(versionedSchema: ProbeV2.self), at: url)
            new.mainContext.insert(ProbeV2.Probe(name: "Made-up toast", grams: 60))
            try new.mainContext.save()
        }
        let before = try Data(contentsOf: url)
        do {
            let old = try container(Schema(versionedSchema: ProbeV1.self), at: url)
            let rows = try old.mainContext.fetch(FetchDescriptor<ProbeV1.Probe>())
            print("DX18_RESULT: the older build OPENS the newer store; rows: \(rows.count)")
            #expect(rows.map(\.name) == ["Made-up toast"])
            // The older build writes once, then the newer build comes back (the fix goes out).
            rows.first?.name = "Made-up toast, edited"
            try old.mainContext.save()
        } catch {
            print("DX18_RESULT: the older build FAILS to open the newer store: \(type(of: error))")
            #expect(FileManager.default.fileExists(atPath: url.path))
            #expect(try Data(contentsOf: url).count >= before.count / 2)
            return
        }
        let again = try container(Schema(versionedSchema: ProbeV2.self), at: url)
        let rows = try again.mainContext.fetch(FetchDescriptor<ProbeV2.Probe>())
        print("DX18_RESULT: back on the newer build: name \(rows.first?.name ?? "none"), added field "
              + "\(rows.first.map { String($0.grams) } ?? "none") (60 means kept, 0 means lost)")
        #expect(rows.count == 1)
        #expect(rows.first?.name == "Made-up toast, edited")
        #expect(rows.first?.grams == 0, "the added field's value survived a rollback: update CLAUDE.md")
    }
}
