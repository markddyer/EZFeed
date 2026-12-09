import EZFeedRules
import SwiftUI

/// DR-11, Design T7: the first day, after the profile. Step 1 "What's in your kitchen?": one box to type or dictate
/// everything at once; the AI reads it as it reads Type it (N12: no signal, it waits) and the owner unticks any wrong
/// food. Step 2 "Scan packets". Step 3 "20 foods. Ideas ready." and Today. Every step has "Skip".
struct KitchenListView: View {
    enum Step: Equatable {
        case type
        case reading
        case waits
        case review
        case scan
        case ready
    }

    @Environment(AppModel.self) private var model
    @State private var step = Step.type
    @State private var words = ""
    @State private var finds: [KitchenFind] = []
    @State private var unticked: Set<UUID> = []
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Palette.background.ignoresSafeArea())
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if step != .ready {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Skip") { skip() }
                        }
                    }
                }
        }
    }

    private var title: String {
        switch step {
        case .type, .reading, .waits, .review: ScreenLines.kitchen
        case .scan: ScreenLines.scanPackets
        case .ready: ""
        }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .type:
            VStack(alignment: .leading, spacing: 12) {
                TextField("Greek yoghurt, apples, cheddar...", text: $words, axis: .vertical)
                    .lineLimit(4...10)
                    .textRole(.body)
                    .foregroundStyle(Palette.ink)
                    .padding(12)
                    .surface()
                    .focused($typing)
                    .accessibilityIdentifier("kitchenWords")
                Button("Find foods") { Task { await read() } }
                    .buttonStyle(FilledButtonStyle())
                    .disabled(words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(16)
            .onAppear { typing = true }
        case .reading:
            VStack(spacing: 12) {
                ProgressView()
                Text(ScreenLines.reading).textRole(.body).foregroundStyle(Palette.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .waits:
            VStack(alignment: .leading, spacing: 12) {
                Text(ScreenLines.waits).textRole(.answer).foregroundStyle(Palette.ink)
                Button("Try again") { Task { await read() } }
                    .buttonStyle(FilledButtonStyle())
            }
            .padding(16)
        case .review:
            review
        case .scan:
            ScanLoopView { step = .ready }
        case .ready:
            VStack(alignment: .leading, spacing: 12) {
                Text(Words.libraryReady(model.myFoods.count)).textRole(.answer).foregroundStyle(Palette.ink)
                Button("Open Today") { model.finishKitchenStep() }
                    .buttonStyle(FilledButtonStyle())
            }
            .padding(16)
        }
    }

    private var review: some View {
        List {
            Text(Words.foodsFound(finds.count))
                .textRole(.headline)
                .foregroundStyle(Palette.ink)
                .listRowBackground(Color.clear)
            ForEach(finds) { find in
                Button {
                    if unticked.contains(find.id) { unticked.remove(find.id) } else { unticked.insert(find.id) }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: unticked.contains(find.id) ? "circle" : "checkmark.circle.fill")
                            .foregroundStyle(unticked.contains(find.id) ? Palette.secondary : Palette.action)
                        FoodRow(food: find.food, detail: find.grams.map { Words.grams($0) })
                    }
                }
                .buttonStyle(.plain)
                .listRowBackground(Palette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .bottom) {
            Button("Add") {
                model.addKitchenFoods(finds.filter { !unticked.contains($0.id) })
                step = .scan
            }
            .buttonStyle(FilledButtonStyle())
            .padding(16)
            .background(Palette.background)
        }
    }

    private func read() async {
        typing = false
        step = .reading
        switch await model.readKitchenList(words) {
        case .success(let found):
            finds = found
            unticked = []
            step = found.isEmpty ? .type : .review
        case .failure:
            step = .waits
        }
    }

    private func skip() {
        switch step {
        case .type, .reading, .waits, .review: step = .scan
        case .scan: step = .ready
        case .ready: model.finishKitchenStep()
        }
    }
}
