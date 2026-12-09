import EZFeedAI
import EZFeedRules
import Foundation
import os

/// What a barcode scan found (Part 5).
enum PacketFind {
    /// Already in My foods: the cached lookup (works with no signal, N12).
    case known(FoodRecord)
    /// Open Food Facts has it.
    case found(PacketInfo)
    /// Not in Open Food Facts, or with no values: offer the label photo.
    case notFound
    /// No signal: offer the label photo, read later (N12).
    case noSignal
}

/// What a name search for UK packets found (N2, owner's choice C, 9 Dec 2026).
enum PacketSearch: Equatable {
    case found([PacketHit])
    case noSignal
    /// Open Food Facts answered with an error (busy, or its limit of 10 searches a minute).
    case failed
}

/// What a label photo became (N12).
enum LabelRead {
    case read(FoodRecord)
    /// Saved against the barcode, "Reading later"; tried again when signal returns.
    case later(FoodRecord)
}

/// One food found in the first-run kitchen list (DR-11), ticked by default.
struct KitchenFind: Identifiable, Hashable {
    let id = UUID()
    var food: Food
    var grams: Double?
}

extension AppModel {
    private static let log = Logger(subsystem: "EZFeed", category: "packet")

    // MARK: Barcode (Part 5)

    /// Cache first (My foods), then Open Food Facts. Only the barcode number is sent (N10).
    func findPacket(barcode: String) async -> PacketFind {
        if let saved = savedFood(for: .packet(barcode: barcode)) { return .known(saved) }
        guard !launch.isSample, let url = OpenFoodFacts.url(barcode: barcode) else { return .notFound }
        var request = URLRequest(url: url, timeoutInterval: 10)
        // Open Food Facts asks every app to name itself; no personal detail (global rules).
        request.setValue("EZFeed/1.0 (iOS; personal app)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if (response as? HTTPURLResponse)?.statusCode == 404 { return .notFound }
            switch OpenFoodFacts.parse(data, barcode: barcode) {
            case .success(let info): return .found(info)
            case .failure: return .notFound
            }
        } catch {
            Self.log.error("packet: lookup failed: no signal")
            return .noSignal
        }
    }

    /// N2 (owner's choice C, 9 Dec 2026): UK packets by name, for a food no table has. Only the food's words are
    /// sent (N10); sample mode never calls out.
    func searchPackets(_ words: String) async -> PacketSearch {
        guard !launch.isSample, let url = OpenFoodFacts.searchURL(words: words) else { return .found([]) }
        var request = URLRequest(url: url, timeoutInterval: 10)
        // Open Food Facts asks every app to name itself; no personal detail (global rules).
        request.setValue("EZFeed/1.0 (iOS; personal app)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200, let hits = OpenFoodFacts.parseSearch(data) else {
                Self.log.error("packet: search failed: status \(status)")
                return .failed
            }
            return .found(hits)
        } catch {
            Self.log.error("packet: search failed: no signal")
            return .noSignal
        }
    }

    /// The picked packet, read in full by its barcode and saved in My foods, as a scan does; nil when it cannot be.
    func addSearchedPacket(_ hit: PacketHit) async -> FoodRecord? {
        switch await findPacket(barcode: hit.barcode) {
        case .known(let record): record
        case .found(let info): addPacket(info, source: "search")
        case .notFound, .noSignal: nil
        }
    }

    /// Saves a packet in My foods (D94: the library fills through use), then links it for vitamins (N9).
    @discardableResult
    func addPacket(_ info: PacketInfo, source: String = "barcode") -> FoodRecord {
        if let saved = savedFood(for: .packet(barcode: info.barcode)) { return saved }
        let record = FoodRecord()
        record.refKind = "packet"
        record.refValue = info.barcode
        record.source = source
        fill(record, name: info.name, label: info.per100g, unclear: [], portion: info.portionGrams, pack: info.packGrams,
             ingredients: info.ingredients, foodType: info.foodType, isDrink: info.isDrink)
        context?.insert(record)
        persist()
        reload()
        Task { await matchPacket(record) }
        return record
    }

    private func fill(_ record: FoodRecord, name: String, label: Nutrients, unclear: [Nutrient], portion: Double?,
                      pack: Double?, ingredients: String, foodType: String, isDrink: Bool) {
        record.name = name
        record.labelJSON = NutrientsCoding.encode(label)
        record.unclearNutrients = unclear.map(\.rawValue)
        // N8: the pack's stated portion; otherwise the whole pack when its size is known; otherwise asked once.
        record.portionGrams = portion ?? pack ?? 0
        record.packGrams = pack ?? 0
        record.ingredientsText = ingredients
        record.ingredientsKnown = !ingredients.isEmpty
        record.foodType = foodType
        record.isDrink = isDrink
        applyLink(record)
    }

    /// N9: the label values merged with the linked CoFID food's vitamins and minerals, and its missing label values
    /// marked "estimated".
    func applyLink(_ record: FoodRecord) {
        let linkedID = record.vitaminsFrom.hasPrefix("cofid:") ? String(record.vitaminsFrom.dropFirst(6)) : nil
        let linked = linkedID.flatMap { table?.food(id: $0) }
        let merged = PacketNutrients.merge(name: record.name, label: NutrientsCoding.decode(record.labelJSON),
                                           isDrink: record.isDrink, linked: linked)
        record.per100gJSON = NutrientsCoding.encode(merged.per100g)
        record.estimatedNutrients = merged.estimated.map(\.rawValue)
        record.kindRaw = merged.kind.rawValue
        record.group = merged.group
    }

    /// N16 at app open: a packet saved by an older build is merged again with its link, so a nutrient the food table
    /// gained (omega-3) reaches it. Only the worked-out figures change; the pack's own values and the link stay.
    func refreshPacketFigures() {
        var changed = false
        for record in myFoods where record.refKind == "packet" && !record.readingLater {
            let before = (record.per100gJSON, record.estimatedNutrients, record.kindRaw, record.group)
            applyLink(record)
            if (record.per100gJSON, record.estimatedNutrients, record.kindRaw, record.group) != before { changed = true }
        }
        if changed {
            persist()
            reload()
        }
    }

    /// N9: Claude Haiku picks the closest of 5 CoFID foods, or none. A failure leaves vitamins unknown until the next
    /// app open (N12).
    func matchPacket(_ record: FoodRecord) async {
        guard record.refKind == "packet", record.vitaminsFrom.isEmpty, !record.readingLater, gateway.canCallAI,
              !busyBarcodes.contains("match:" + record.refValue) else { return }
        busyBarcodes.insert("match:" + record.refValue)
        defer { busyBarcodes.remove("match:" + record.refValue) }
        let shortlist = linkChoices(for: record)
        let request = PacketMatchRequest(productName: record.name, foodType: record.foodType,
                                         choices: shortlist.map { AIChoice(id: $0.id.choiceID, name: $0.name) })
        let result = await gateway.run(.packetMatch(request)) { (reply: AIReply) -> Result<String?, AICheckFailure> in
            guard case .packetMatch(let answer) = reply else { return .failure(AICheckFailure(.badAnswer, "shape")) }
            return PacketMatchCheck.check(answer, request: request, end: .complete)
        }
        guard case .success(let id) = result else { return }
        record.vitaminsFrom = id ?? "none"
        applyLink(record)
        persist()
        reload()
    }

    /// N9 at app open: packets not yet linked.
    func matchWaitingPackets() async {
        for record in myFoods where record.refKind == "packet" && record.vitaminsFrom.isEmpty && !record.readingLater {
            await matchPacket(record)
        }
    }

    /// N9: the foods the link can be changed to (the same 5 the AI chose from).
    func linkChoices(for record: FoodRecord) -> [Food] {
        var list = Shortlist.make(for: record.foodType.isEmpty ? record.name : record.foodType, own: [], table: table)
        for food in Shortlist.make(for: record.name, own: [], table: table) where list.count < 5 && !list.contains(food) {
            list.append(food)
        }
        return list
    }

    /// N9: "shown as 'Vitamins from: [CoFID food]' and can be changed". E3: the owner's choice is never overwritten.
    func relink(_ record: FoodRecord, to food: Food?) {
        record.vitaminsFrom = food?.id.choiceID ?? "none"
        applyLink(record)
        persist()
        reload()
    }

    /// N9: the linked CoFID food's name, or nil when there is no link yet or the AI chose none.
    func linkedName(_ record: FoodRecord) -> String? {
        guard record.vitaminsFrom.hasPrefix("cofid:") else { return nil }
        return table?.food(id: String(record.vitaminsFrom.dropFirst(6)))?.name
    }

    /// N8: "asks once for the pack size from a list of common sizes and remembers it for that barcode".
    func setPackSize(_ record: FoodRecord, grams: Double) {
        record.packGrams = grams
        if record.portionGrams <= 0 { record.portionGrams = grams }
        persist()
        reload()
    }

    // MARK: Label photo (Part 5, E32, N12)

    /// Reads a label photo. The photos are saved against the barcode first, so no signal (or any N12 failure) leaves
    /// "Reading later" and a try when signal returns.
    func readLabel(barcode: String?, photo: Data, ingredients: Data?) async -> LabelRead {
        let ref: FoodRef = barcode.map { .packet(barcode: $0) } ?? .own(UUID())
        let record: FoodRecord
        if let saved = savedFood(for: ref) {
            record = saved
        } else {
            record = FoodRecord()
            let stored = ref.stored
            record.refKind = stored.kind
            record.refValue = stored.value
            record.name = Words.labelWaiting
            record.source = "labelPhoto"
            context?.insert(record)
        }
        record.labelPhoto = photo
        record.ingredientsPhoto = ingredients
        record.readingLater = true
        record.labelTries = 0
        persist()
        reload()
        return await read(record)
    }

    /// N12: when signal returns, waiting labels are read again; automatic tries stop after 3.
    func retryWaitingReads() async {
        for record in myFoods where record.readingLater && record.labelTries < 3 {
            _ = await read(record)
        }
    }

    private func read(_ record: FoodRecord) async -> LabelRead {
        let key = "label:" + record.refValue
        guard let photo = record.labelPhoto, !busyBarcodes.contains(key) else { return .later(record) }
        busyBarcodes.insert(key)
        defer { busyBarcodes.remove(key) }
        let photos = [photo] + (record.ingredientsPhoto.map { [$0] } ?? [])
        let request = LabelPhotoRequest(photoCount: photos.count)
        record.labelTries += 1
        let result = await gateway.run(.label(request, photos: photos)) { (reply: AIReply) -> Result<CheckedLabel, AICheckFailure> in
            guard case .label(let answer) = reply else { return .failure(AICheckFailure(.badAnswer, "shape")) }
            return LabelCheck.check(answer, end: .complete)
        }
        guard case .success(let label) = result else {
            persist()
            return .later(record)
        }
        if record.source.isEmpty { record.source = "labelPhoto" }
        fill(record, name: label.name, label: label.per100g, unclear: label.unclear, portion: label.portionGrams,
             pack: label.packGrams, ingredients: label.ingredients, foodType: label.foodType, isDrink: label.isDrink)
        record.readingLater = false
        // Read: the photos are no longer needed (they would only fill iCloud).
        record.labelPhoto = nil
        record.ingredientsPhoto = nil
        persist()
        reload()
        Task { await matchPacket(record) }
        return .read(record)
    }

    // MARK: Kitchen list (DR-11), read the same way as Type it

    /// Two requests (N2, E39, E40): split the words into foods with usual amounts, then pick each food from a short
    /// list with the owner's own foods first. Only foods with a pick come back; "none" drops the item.
    func readKitchenList(_ words: String) async -> Result<[KitchenFind], AIFailure> {
        let split = await gateway.run(.typedWords(TypedWordsRequest(words: words))) { (reply: AIReply) -> Result<[CheckedTypedItem], AICheckFailure> in
            guard case .typedItems(let answer) = reply else { return .failure(AICheckFailure(.badAnswer, "shape")) }
            return TypedItemsCheck.check(answer, end: .complete)
        }
        guard case .success(let items) = split else {
            if case .failure(let failure) = split { return .failure(failure) }
            return .success([])
        }
        guard !items.isEmpty else { return .success([]) }
        let own = myFoods.map(\.food)
        let lists = items.map { Shortlist.make(for: $0.name, own: own, table: table) }
        let request = FoodPickRequest(items: zip(items, lists).map { item, list in
            FoodPickRequest.Item(name: item.name, choices: list.map { AIChoice(id: $0.id.choiceID, name: $0.name) })
        })
        let picked = await gateway.run(.foodPick(request)) { (reply: AIReply) -> Result<[CheckedPick], AICheckFailure> in
            guard case .foodPick(let answer) = reply else { return .failure(AICheckFailure(.badAnswer, "shape")) }
            return FoodPickCheck.check(answer, request: request, end: .complete)
        }
        switch picked {
        case .failure(let failure):
            return .failure(failure)
        case .success(let picks):
            var finds: [KitchenFind] = []
            var seen = Set<FoodRef>()
            for (index, pick) in picks.enumerated() {
                guard let id = pick.choiceID, let food = lists[index].first(where: { $0.id.choiceID == id }),
                      !seen.contains(food.id) else { continue }
                seen.insert(food.id)
                finds.append(KitchenFind(food: food, grams: items[index].grams))
            }
            return .success(finds)
        }
    }

    /// The owner's ticked foods join My foods with their usual portions (E19: only after the owner's tap).
    func addKitchenFoods(_ finds: [KitchenFind]) {
        for find in finds {
            let record = saveToMyFoods(find.food, portionGrams: find.grams)
            if record.source.isEmpty { record.source = "kitchenList" }
        }
        persist()
    }

    /// DR-11: the kitchen step follows the profile once. Sample mode shows it only in the `kitchen` sample.
    var needsKitchenStep: Bool {
        guard storeState == .open, let profile, !needsProfile else { return false }
        return !profile.kitchenStepDone
    }

    /// N9 and N12 at each app open: link packets not yet linked, and read waiting labels again.
    func catchUpAI() async {
        guard storeState == .open else { return }
        // E14: pages shared from Safari wait in the shared folder until the app opens.
        await importSharedPages()
        guard gateway.canCallAI else { return }
        await retryWaitingReads()
        await matchWaitingPackets()
        await retryWaitingRecipes()
    }

    func finishKitchenStep() {
        profile?.kitchenStepDone = true
        persist()
        reload()
    }
}
