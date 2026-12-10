import EZFeedRules
import SwiftUI

/// N14: the week's shopping by aisle. A tap ticks "Already got it"; a swipe marks a staple, which is then hidden.
struct ShoppingListView: View {
    @Environment(AppModel.self) private var model
    @State private var message: String?
    @State private var adding = false
    @State private var sideBar = EdgeInsets()

    var body: some View {
        let list = model.shopping
        let text = model.shoppingText(list)
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    // E59: the list names its week.
                    Text(Words.week(model.planWeek, today: model.today, calendar: model.calendar))
                        .textRole(.detail).foregroundStyle(Palette.secondary)
                    if list.isEmpty {
                        StateLine(text: model.rows(on: model.planDays).isEmpty ? ScreenLines.nothingToBuy
                                      : ScreenLines.gotEverything)
                    }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
            }
            ForEach(list.aisles, id: \.aisle) { aisle, items in
                Section {
                    ForEach(items) { item in row(item, got: list.got.contains(item.id)) }
                } header: {
                    Text(Words.aisle(aisle)).textRole(.headline).foregroundStyle(Palette.ink).textCase(nil)
                }
                .listRowBackground(Palette.surface)
            }
            if !list.staples.isEmpty {
                Section {
                    ForEach(list.staples) { item in
                        HStack {
                            Text(Words.short(item.name)).textRole(.body).foregroundStyle(Palette.secondary)
                            Spacer()
                            Button("Show") { model.setStaple(item, false) }.buttonStyle(CapsuleButtonStyle())
                        }
                    }
                } header: {
                    Text(ScreenLines.staples).textRole(.headline).foregroundStyle(Palette.secondary).textCase(nil)
                }
                .listRowBackground(Palette.surface)
            }
        }
        // The same 16 pt edges as the buttons below and every other screen. A list's margins count from the window's
        // edge, so the Duo's side bar (right, or left when side by side) is added.
        .contentMargins(.leading, sideBar.leading + 16, for: .scrollContent)
        .contentMargins(.trailing, sideBar.trailing + 16, for: .scrollContent)
        .onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { sideBar = $0 }
        .scrollContentBackground(.hidden)
        .background(Palette.background)
        .navigationTitle(ScreenLines.shopping)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if !list.toBuy.isEmpty { buttons(list, text: text) }
        }
    }

    private func row(_ item: ShoppingItem, got: Bool) -> some View {
        Button {
            withAnimation(.smooth) { model.setGot(item, !got) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: got ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(got ? Palette.fibre : Palette.secondary)
                    .contentTransition(.symbolEffect(.replace))
                Text(Words.shopping(item))
                    .textRole(.body)
                    .foregroundStyle(got ? Palette.secondary : Palette.ink)
                    .strikethrough(got)
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(got ? .isSelected : [])
        .swipeActions(edge: .trailing) {
            Button(ScreenLines.staple) { model.setStaple(item, true) }.tint(Palette.action)
        }
    }

    private func buttons(_ list: AppModel.Shopping, text: String) -> some View {
        VStack(spacing: 10) {
            if let message { Text(message).textRole(.detail).fontWeight(.semibold).foregroundStyle(Palette.ink) }
            AdaptiveStack(spacing: 10) {
                Button(ScreenLines.toReminders) { addToReminders(list) }
                    .buttonStyle(FilledButtonStyle())
                    .disabled(adding)
                ShareLink(item: text) { Text(ScreenLines.share) }
                    .buttonStyle(OutlinedButtonStyle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Palette.background)
        .smoothChange(message)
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
