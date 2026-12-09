import EZFeedAI
import EZFeedRules
import Foundation
import Testing
@testable import EZFeedDev

/// Build step 3 through the app model: the kitchen list (DR-11), the label photo (Part 5, N12) and pack size (N8).
/// AI answers come from recordings or a script: nothing here calls Claude.
@MainActor
struct PacketFlowTests {
    func model(_ sample: SampleData, transport: any AITransport) async -> AppModel {
        let model = AppModel(launch: AppLaunch(sample: sample, screen: .today, clock: at("2026-12-08T08:30")),
                             calendar: london, transport: transport)
        await model.start()
        return model
    }

    /// Design T7: the 14 recorded kitchen items each find their own UK food table entry.
    @Test func dt7_kitchenListFindsFourteenDistinctFoods() async throws {
        let model = await model(.kitchen, transport: RecordedTransport())
        #expect(model.needsKitchenStep)
        let finds = try await model.readKitchenList(RecordedAI.kitchenWords).get()
        #expect(finds.count == 14)
        #expect(Set(finds.map(\.food.id)).count == 14)
        model.addKitchenFoods(finds)
        #expect(model.myFoods.count == 14)
        model.finishKitchenStep()
        #expect(!model.needsKitchenStep)
    }

    /// N12: no signal saves the photo as "Reading later"; when signal returns it is read, filled and the photo goes.
    @Test func n12_aLabelPhotoWithNoSignalIsReadLater() async {
        let transport = ScriptedTransport([.fail(URLError(.notConnectedToInternet)), .answer(.label(RecordedAI.oatBar))])
        let model = await model(.empty, transport: transport)
        guard case .later(let record) = await model.readLabel(barcode: "5000000000017", photo: Data([1, 2, 3]),
                                                               ingredients: nil) else {
            Issue.record("expected Reading later")
            return
        }
        #expect(record.readingLater)
        #expect(record.labelPhoto == Data([1, 2, 3]))
        #expect(Words.source(record) == "Reading later")

        await model.retryWaitingReads()
        #expect(!record.readingLater)
        #expect(record.name == "Made-up Oat Bar")
        #expect(record.portionGrams == 40)
        #expect(record.labelPhoto == nil)
        #expect(Words.source(record) == "Label photo")
    }

    /// N12: automatic label retries stop after 3 tries; the photo stays saved.
    @Test func n12_labelRetriesStopAfterThreeTries() async {
        let transport = ScriptedTransport([])
        let model = await model(.empty, transport: transport)
        _ = await model.readLabel(barcode: "5000000000024", photo: Data([9]), ingredients: nil)
        await model.retryWaitingReads()
        await model.retryWaitingReads()
        await model.retryWaitingReads()
        #expect(await transport.calls == 3)
        let record = model.savedFood(for: .packet(barcode: "5000000000024"))
        #expect(record?.readingLater == true)
        #expect(record?.labelPhoto == Data([9]))
    }

    /// N8: a packet with no portion and no pack size asks once; the answer becomes its portion.
    @Test func n8_packSizeIsAskedOnceAndRemembered() async {
        let model = await model(.empty, transport: ScriptedTransport([]))
        let info = PacketInfo(barcode: "5000000000031", name: "Made-up Crisps", per100g: Nutrients([.energyKcal: 520]),
                              portionGrams: nil, packGrams: nil, ingredients: "", foodType: "crisps", isDrink: false)
        let record = model.addPacket(info)
        #expect(record.portionGrams == 0)
        model.setPackSize(record, grams: 25)
        #expect(record.portionGrams == 25)
        #expect(record.packGrams == 25)
    }

    /// N9 and E3: the owner's link choice is kept; the AI never matches a packet that already has a link.
    @Test func n9_theOwnersLinkIsNeverOverwritten() async {
        let transport = ScriptedTransport([])
        let model = await model(.empty, transport: transport)
        let info = PacketInfo(barcode: "5000000000048", name: "Made-up Oat Bar", per100g: Nutrients([.energyKcal: 441]),
                              portionGrams: 40, packGrams: nil, ingredients: "Oats", foodType: "cereal bars",
                              isDrink: false)
        let record = model.addPacket(info)
        model.relink(record, to: nil)
        #expect(record.vitaminsFrom == "none")
        let calls = await transport.calls
        await model.matchPacket(record)
        #expect(await transport.calls == calls)
        #expect(record.vitaminsFrom == "none")
    }

    /// Owner, 9 Dec 2026: every scanned food had been logged. A scan now saves the packet in My foods and stops;
    /// nothing is logged until "Log it".
    @Test func part5_aScanSavesTheFoodButNeverLogsIt() async throws {
        let model = await model(.empty, transport: ScriptedTransport([]))
        let info = PacketInfo(barcode: "5000000000062", name: "Made-up Oat Bar", per100g: Nutrients([.energyKcal: 441]),
                              portionGrams: 40, packGrams: nil, ingredients: "Oats", foodType: "cereal bars",
                              isDrink: false)
        let first = ScanView.step(after: .found(info), barcode: info.barcode, model: model)
        guard case .saved(let food, let already) = first else {
            Issue.record("expected Saved to My foods")
            return
        }
        #expect(!already)
        #expect(food.name == "Made-up Oat Bar")
        let record = try #require(model.savedFood(for: .packet(barcode: info.barcode)))
        #expect(model.entries.isEmpty)

        #expect(ScanView.step(after: .known(record), barcode: info.barcode, model: model)
            == .saved(record.food, already: true))
        #expect(ScanView.step(after: .notFound, barcode: "5000000000079", model: model)
            == .notFound(barcode: "5000000000079"))
        #expect(model.entries.isEmpty)
    }

    /// N16: a packet saved before omega-3 existed gains it from its link at app open; the pack's own values and the
    /// link stay as they were, and nothing is asked of the AI.
    @Test func n16_anOlderPacketGainsOmega3FromItsLink() async {
        let transport = ScriptedTransport([])
        let model = await model(.empty, transport: transport)
        let info = PacketInfo(barcode: "5000000000055", name: "Made-up Mackerel in Water",
                              per100g: Nutrients([.energyKcal: 200]), portionGrams: 125, packGrams: 125,
                              ingredients: "Mackerel, water, salt", foodType: "canned mackerel", isDrink: false)
        let record = model.addPacket(info)
        model.relink(record, to: model.table?.food(id: "16-393")?.asFood)
        // As an older build saved it: the merged figures without omega-3.
        var old = NutrientsCoding.decode(record.per100gJSON)
        old[.omega3G] = nil
        record.per100gJSON = NutrientsCoding.encode(old)
        let label = record.labelJSON
        let calls = await transport.calls
        #expect(model.savedFood(for: .packet(barcode: "5000000000055"))?.food.per100g[.omega3G] == nil)

        model.refreshPacketFigures()
        #expect(record.food.per100g[.omega3G] == 4.05)
        #expect(record.food.kind.contains(.oilyFish))
        #expect(record.labelJSON == label)
        #expect(record.vitaminsFrom == "cofid:16-393")
        #expect(await transport.calls == calls)
    }

    /// Owner's choice C (9 Dec 2026): a packet picked from the UK packet search is read by its barcode, as a scan;
    /// one already in My foods is reused, never saved twice. Sample mode never calls Open Food Facts.
    @Test func n2_aSearchedPacketAlreadySavedIsReused() async {
        let model = await model(.empty, transport: ScriptedTransport([]))
        #expect(await model.searchPackets("green curry paste") == .found([]))
        let info = PacketInfo(barcode: "5000000000079", name: "Made-up Green Curry Paste",
                              per100g: Nutrients([.energyKcal: 110, .saltG: 4.5]), portionGrams: nil, packGrams: 195,
                              ingredients: "Green chilli, lemongrass, salt", foodType: "curry pastes", isDrink: false)
        let saved = model.addPacket(info)
        let hit = PacketHit(barcode: "5000000000079", name: "Made-up Green Curry Paste", brand: "Nobody Foods",
                            energyKcal: 110)
        let picked = await model.addSearchedPacket(hit)
        #expect(picked === saved)
        #expect(model.ownFoods.filter { $0.food.name == "Made-up Green Curry Paste" }.count == 1)
        let unknown = PacketHit(barcode: "5000000000086", name: "Made-up Paste", brand: "", energyKcal: 90)
        #expect(await model.addSearchedPacket(unknown) == nil)
    }
}
