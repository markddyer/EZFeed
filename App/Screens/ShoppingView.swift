import EZFeedRules
import SwiftUI

/// Shopping (N14, DR-31): "What do I buy?" The week's list by aisle. A tap ticks "Already got it"; a swipe marks a
/// staple, which is then hidden. The share button sends it out (Part 8). Open: the aisles in two halves.
struct ShoppingView: View {
    @Environment(AppModel.self) private var model
    @State private var message: String?
    @State private var adding = false

    var body: some View {
        let list = model.shopping
        let halves = Self.halves(list.aisles.map { $0.items.count })
        NavigationStack {
            TabPage { open in
                PageTitle(title: ScreenLines.shoppingTab, line: list.toBuy.isEmpty ? nil : Words.toBuy(list.toBuy.count))
                if list.toBuy.isEmpty {
                    StateLine(text: model.rows(on: model.planDays).isEmpty ? ScreenLines.nothingToBuy
                        : ScreenLines.gotEverything)
                }
                aisles(open ? Array(list.aisles.prefix(halves)) : list.aisles, list)
                if !open { staples(list) }
            } second: {
                aisles(Array(list.aisles.dropFirst(halves)), list).padding(.top, 8)
                staples(list)
            }
            .safeAreaInset(edge: .bottom) {
                if let message { LoggedBar(text: message, undo: nil, changeAmount: nil).pinnedBottom() }
            }
            .smoothChange(message)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu(ScreenLines.share, systemImage: "square.and.arrow.up") {
                        ShareLink(item: model.shoppingText(list)) { Label(ScreenLines.share, systemImage: "square.and.arrow.up") }
                        Button(ScreenLines.toReminders, systemImage: "checklist") { addToReminders(list) }
                            .disabled(adding)
                    }
                    .disabled(list.toBuy.isEmpty)
                }
            }
        }
        .task(id: message) {
            guard message != nil else { return }
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { message = nil }
        }
    }

    /// How many aisles go in the open phone's left half, so both halves are about as long.
    static func halves(_ counts: [Int]) -> Int {
        // A title takes about as much room as one row.
        let total = counts.reduce(0) { $0 + $1 + 1 }
        var left = 0
        for (index, count) in counts.enumerated() {
            if left * 2 >= total { return index }
            left += count + 1
        }
        return counts.count
    }

    private func aisles(_ aisles: [(aisle: Aisle, items: [ShoppingItem])], _ list: AppModel.Shopping) -> some View {
        ForEach(aisles, id: \.aisle) { aisle, items in
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    AislePicture(aisle: aisle)
                    Text(Words.aisle(aisle)).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                }
                RowList(items: items, inset: 52) { item in
                    row(item, got: list.got.contains(item.id))
                        .swipeActions(edge: .trailing) {
                            Button(ScreenLines.staple, systemImage: "eye.slash") { model.setStaple(item, true) }
                                .tint(TileColour.type)
                        }
                }
                .swipeActionsContainer()
            }
        }
    }

    private func row(_ item: ShoppingItem, got: Bool) -> some View {
        let words = Words.shoppingRow(item)
        return Button {
            withAnimation(.smooth) { model.setGot(item, !got) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: got ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 25))
                    .foregroundStyle(got ? Palette.fibre : Palette.ink)
                    .contentTransition(.symbolEffect(.replace))
                AdaptiveStack(spacing: 8) {
                    Text(words.name)
                        .textRole(.body)
                        .foregroundStyle(.quiet(when: got, else: Palette.ink))
                        .strikethrough(got)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !words.amount.isEmpty { Text(words.amount).textRole(.detail).foregroundStyle(.quiet) }
                }
            }
            .frame(minHeight: 46)
            .contentShape(.rect)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.shopping(item))
        .accessibilityAddTraits(got ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder private func staples(_ list: AppModel.Shopping) -> some View {
        if !list.staples.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(ScreenLines.staples).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                RowList(items: list.staples, inset: 14) { item in
                    HStack(spacing: 12) {
                        Text(Words.short(item.name)).textRole(.body).foregroundStyle(.quiet)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Show") { model.setStaple(item, false) }.buttonStyle(CapsuleButtonStyle()).fixedSize()
                    }
                    .frame(minHeight: 46)
                }
            }
        }
    }

    /// Part 8. With no permission the Share button is the way: the line says so. Never with made-up data.
    private func addToReminders(_ list: AppModel.Shopping) {
        guard !model.launch.isSample else { return }
        adding = true
        Task {
            switch await RemindersExport.add(list.toBuy.map(Words.shopping)) {
            case .added(let count): message = Words.addedToReminders(count)
            case .useText: message = ScreenLines.remindersOff
            }
            adding = false
        }
    }
}

/// A small picture beside an aisle's name.
struct AislePicture: View {
    let aisle: Aisle

    var body: some View {
        let (emoji, tint): (String, FoodPicture.Tint) = switch aisle {
        case .fruitVeg: ("🥕", .veg)
        case .bread: ("🍞", .grain)
        case .dairyEggs: ("🥛", .dairy)
        case .meatFish: ("🐟", .fish)
        case .cupboard: ("🥫", .pot)
        case .snacks: ("🥜", .nut)
        case .drinks: ("🧃", .drink)
        case .other: ("🛒", .fruit)
        }
        Text(verbatim: emoji).font(.system(size: 19))
            .frame(width: 32, height: 32)
            .background(tint.colour, in: .rect(cornerRadius: 10))
            .accessibilityHidden(true)
    }
}
