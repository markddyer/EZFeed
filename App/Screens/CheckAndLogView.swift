import EZFeedRules
import SwiftUI

/// What the Check and log sheet works on: a food to log, or a logged item to change (DR-13).
enum CheckItem: Hashable, Identifiable {
    case new(Food)
    case edit(LogEntry)

    var id: String {
        switch self {
        case .new(let food): "new-\(food.id)"
        case .edit(let entry): "edit-\(entry.id)"
        }
    }
}

/// The shared Check and log sheet (DESIGN.md shared part 4, DR-7, DR-13): name and source, amount with the N8 quick
/// buttons, what it adds, the time, and one full-width "Log it" (or "Save" and "Delete").
struct CheckAndLogView: View {
    @Environment(AppModel.self) private var model
    let item: CheckItem
    /// When the owner first saw this food (Type it opened), for the median seconds per log (ENG-T21).
    var startedAt: Date?
    let done: () -> Void

    @State private var grams: Double = 0
    @State private var time = Date()
    @State private var ready = false
    @FocusState private var typing: Bool

    private var name: String {
        switch item {
        case .new(let food): food.name
        case .edit(let entry): entry.name
        }
    }

    private var ref: FoodRef {
        switch item {
        case .new(let food): food.id
        case .edit(let entry): entry.food
        }
    }

    /// N8: the quick buttons are shares of the usual portion; 100 g when the food has none.
    private var portion: Double {
        if let saved = model.savedFood(for: ref), saved.portionGrams > 0 { return saved.portionGrams }
        switch item {
        case .new(let food): return food.portionGrams ?? 100
        case .edit(let entry): return entry.grams > 0 ? entry.grams : 100
        }
    }

    /// DR-37 (R8): a recipe is logged in servings. An entry logged before its recipe changed keeps its grams.
    private var inServings: Bool {
        guard case .recipe = ref, let saved = model.savedFood(for: ref), saved.portionGrams > 0 else { return false }
        if case .edit(let entry) = item { return model.servings(entry.grams, of: ref) != nil }
        return true
    }

    /// The food as saved now: a packet's link or pack size can change while the sheet is open (N8, N9).
    private func current(_ food: Food) -> Food {
        packet?.food ?? food
    }

    private var preview: LogEntry {
        switch item {
        case .new(let food):
            return LogWriter.entry(for: current(food), grams: grams, eatenAt: time, calendar: model.calendar)
        case .edit(let entry):
            var changed = LogWriter.changingGrams(of: entry, to: grams)
            changed.eatenAt = time
            changed.foodDay = FoodDay(containing: time, calendar: model.calendar)
            return changed
        }
    }

    /// The saved packet behind this item, if it is one (Part 2, N8, N9).
    private var packet: FoodRecord? {
        guard let saved = model.savedFood(for: ref), saved.refKind == "packet" else { return nil }
        return saved
    }

    private var sourceLine: String {
        if let packet { return Words.source(packet) }
        return model.savedFood(for: ref) != nil ? "My foods" : Words.source(ref)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                    Text(sourceLine).textRole(.detail).foregroundStyle(.quiet).onPage()
                }
                if case .new = item, let packet, packet.portionGrams <= 0 { packSize(packet) }
                AmountField(grams: $grams, portion: portion, typing: $typing, inServings: inServings)
                Text(Words.adds(preview.nutrients))
                    .textRole(.body)
                    .foregroundStyle(Palette.ink)
                    .contentTransition(.numericText())
                    .smoothChange(grams)
                if let packet { packetLines(packet) }
                ForEach(lines, id: \.self) { WarningLine(text: $0) }
                DatePicker("Time", selection: $time, in: ...model.now.addingTimeInterval(3600),
                           displayedComponents: [.date, .hourAndMinute])
                    .textRole(.body)
                    .foregroundStyle(Palette.ink)
            }
            .padding(16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .fadesAtFoot()  // DR-45: no band behind the buttons
        .safeAreaInset(edge: .bottom) { buttons.pinnedBand().padding(16) }  // DR-42: the corner's food lies above them
        .dayPage()
        .onAppear(perform: start)
    }

    /// N8: a packet with no stated portion and no pack size asks once; the answer is saved against the barcode.
    private func packSize(_ packet: FoodRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(ScreenLines.packSize).textRole(.headline).foregroundStyle(Palette.ink)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Words.packSizes, id: \.self) { size in
                        Button(Words.grams(size)) {
                            typing = false
                            model.setPackSize(packet, grams: size)
                            grams = size
                        }
                        .buttonStyle(ChipButtonStyle(selected: false))
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    /// N9: estimated and unclear values, and where the vitamins come from (the owner can change the link).
    @ViewBuilder private func packetLines(_ packet: FoodRecord) -> some View {
        let estimated = packet.estimatedNutrients.compactMap(Nutrient.init(rawValue:))
        let unclear = packet.unclearNutrients.compactMap(Nutrient.init(rawValue:))
        if !estimated.isEmpty {
            Text(Words.estimated(estimated)).textRole(.detail).foregroundStyle(.quiet)
        }
        if !unclear.isEmpty { WarningLine(text: Words.unclear(unclear)) }
        if !packet.vitaminsFrom.isEmpty {
            Menu {
                ForEach(model.linkChoices(for: packet), id: \.id) { food in
                    Button(food.name) { model.relink(packet, to: food) }
                }
                Button("None") { model.relink(packet, to: nil) }
            } label: {
                Text(Words.vitaminsFrom(model.linkedName(packet) ?? "none"))
                    .textRole(.detail)
                    .foregroundStyle(Palette.link)
            }
        }
    }

    private var lines: [String] {
        guard case .new(let food) = item else { return [] }
        return model.logWarnings([food], adding: grams > 0 ? [preview] : [])
    }

    @ViewBuilder private var buttons: some View {
        switch item {
        case .new(let food):
            Button("Log it") {
                let seconds = startedAt.map { Date().timeIntervalSince($0) }
                model.log(current(food), grams: grams, at: abs(time.timeIntervalSince(model.now)) < 60 ? nil : time,
                          via: "check", seconds: seconds)
                done()
            }
            .buttonStyle(FilledButtonStyle())
            .disabled(grams <= 0)
        case .edit(let entry):
            AdaptiveStack(spacing: 8) {
                Button("Delete", role: .destructive) {
                    model.deleteWithUndo(entry.id)
                    done()
                }
                .buttonStyle(OutlinedButtonStyle())
                Button("Save") {
                    model.update(preview)
                    done()
                }
                .buttonStyle(FilledButtonStyle())
                .disabled(grams <= 0)
            }
        }
    }

    private func start() {
        guard !ready else { return }
        ready = true
        switch item {
        case .new:
            grams = portion
            time = model.now
        case .edit(let entry):
            grams = entry.grams
            time = entry.eatenAt
        }
    }
}

extension AppModel {
    /// Limits these entries would pass (E49: logging is never blocked) and the never list (D14). One food's check and a
    /// typed meal's use the same lines. The entries are for one day.
    func logWarnings(_ foods: [Food], adding entries: [LogEntry]) -> [String] {
        var lines: [String] = []
        func add(_ line: String) { if !lines.contains(line) { lines.append(line) } }
        for food in foods {
            switch neverList.verdict(for: food) {
            case .blocked(let word): add("On your never list: \(word).")
            case .ingredientsUnknown: add("Ingredients unknown: check for \(neverList.words.joined(separator: ", ")).")
            case .allowed: break
            }
        }
        if let day = entries.first?.foodDay, let targets {
            let check = LimitCheck(targets: targets, standIns: standIns, today: day, entries: self.entries,
                                   calendar: calendar)
            let already = Set(check.breaches())
            if let first = check.breaches(adding: entries).first(where: { !already.contains($0) }) {
                add(Words.overIfLogged(first))
            }
        }
        return lines
    }
}

/// N8: the amount in grams, with the quick buttons: shares of the usual portion. DR-37 (R8): a recipe's amount is in
/// servings, with ½, 1, 1½ and 2.
struct AmountField: View {
    @Binding var grams: Double
    let portion: Double
    @FocusState.Binding var typing: Bool
    var inServings = false

    static let servingShares: [Double] = [0.5, 1, 1.5, 2]

    private var servings: Binding<Double> {
        Binding(get: { portion > 0 ? grams / portion : 0 }, set: { grams = $0 * portion })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                // The "0" keeps the field as wide as its number, so "g" stands beside it.
                if inServings {
                    TextField("Servings", value: servings, format: .number.precision(.fractionLength(0...2)),
                              prompt: Text("0"))
                        .keyboardType(.decimalPad)
                        .focused($typing)
                        .textRole(.answer)
                        .foregroundStyle(Palette.ink)
                        .fixedSize()
                    Text(grams > portion ? "servings" : "serving").textRole(.headline).foregroundStyle(.quiet)
                } else {
                    TextField("Grams", value: $grams, format: .number.precision(.fractionLength(0...1)), prompt: Text("0"))
                        .keyboardType(.decimalPad)
                        .focused($typing)
                        .textRole(.answer)
                        .foregroundStyle(Palette.ink)
                        .fixedSize()
                    Text("g").textRole(.headline).foregroundStyle(.quiet)
                }
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(inServings ? Self.servingShares : LogWriter.quickAmounts, id: \.self) { share in
                        let value = inServings ? portion * share : (portion * share).rounded()
                        Button(inServings ? Self.shareLabel(share) : Self.shareLabel(share) + " · " + Words.grams(value)) {
                            typing = false
                            grams = value
                        }
                        .buttonStyle(ChipButtonStyle(selected: abs(grams - value) < 0.5))
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    /// N8: "¼", "½", "1", "1½", "2".
    static func shareLabel(_ share: Double) -> String {
        switch share {
        case 0.25: "¼"
        case 0.5: "½"
        case 1.5: "1½"
        default: Words.number(share)
        }
    }
}

/// A quick-amount chip: fully round (DESIGN.md "Corners").
struct ChipButtonStyle: ButtonStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textRole(.detail)
            .fontWeight(.medium)
            .foregroundStyle(selected ? Palette.onAction : Palette.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.box(when: !selected, else: Palette.action), in: .capsule)
            .overlay(Capsule().strokeBorder(selected ? .clear : Palette.edge, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// The sheet wrapper: half height first (DR-7), the system's own shape and movement.
struct CheckAndLogSheet: View {
    let item: CheckItem
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            CheckAndLogView(item: item) { dismiss() }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", systemImage: "xmark") { dismiss() }
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .halfSheet()
    }
}
