import EZFeedAI
import EZFeedRules
import SwiftUI

/// "Ideas from my fridge" (Part 7, DR-10): one photo, then what to eat from it now, and the shopping lines it shows.
/// The lines are ticked here first; they change the list only when the owner taps the button (E19, N14).
struct FridgeView: View {
    enum Step: Equatable { case photo, reading, result(FridgeRead) }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.photo
    @State private var camera = CameraGate.state
    /// The matching shopping lines when the photo was read, and the ones still ticked.
    @State private var lines: [ShoppingItem] = []
    @State private var ticked: Set<String> = []
    @State private var saved = false

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.background.ignoresSafeArea())
                .navigationTitle(ScreenLines.fridgeIdeas)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", systemImage: "xmark") { dismiss() }
                    }
                }
        }
        .task { await start() }
    }

    /// The first photo, and "Retake".
    private func start() async {
        #if EZFEED_DEV
        // Recorded answers need no photo, and the simulator has no camera.
        if RecordedAI.isOn { return read(Data()) }
        #endif
        step = .photo
        camera = await CameraGate.ask() ? .allowed : .off
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .photo where camera == .off:
            CameraOffView()
        case .photo where camera == .notAsked:
            Color.clear
        case .photo:
            if BarcodeScanner.canScan {
                LabelCamera(back: "Cancel", taken: taken)
            } else {
                PhotoTaker(taken: taken).ignoresSafeArea()
            }
        case .reading:
            VStack(spacing: 12) {
                ProgressView()
                Text(ScreenLines.reading).textRole(.body).foregroundStyle(Palette.secondary)
            }
        case .result(.nothing):
            problem(ScreenLines.noResults) {
                Button(ScreenLines.retake) { Task { await start() } }.buttonStyle(FilledButtonStyle())
            }
        case .result(.failed):
            problem(ScreenLines.cantReadPhoto) {
                Button("Done") { dismiss() }.buttonStyle(FilledButtonStyle())
            }
        case .result(.found(let seen)):
            result(seen)
        }
    }

    private func problem<Buttons: View>(_ line: String, @ViewBuilder buttons: () -> Buttons) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(line).textRole(.answer).foregroundStyle(Palette.ink)
            buttons()
            Spacer()
        }
        .padding(16)
    }

    private func result(_ seen: [MealItem]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Words.foodsFound(seen.count)).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                    Text(seen.map { Words.few(model.food(of: $0)?.name ?? $0.name) }.joined(separator: ", "))
                        .textRole(.detail).foregroundStyle(Palette.secondary)
                }
                ideas(model.fridgeIdeas(seen))
                shopping
                Button(ScreenLines.retake) { Task { await start() } }.buttonStyle(OutlinedButtonStyle())
            }
            .padding(16)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder private func ideas(_ state: NowCard.State) -> some View {
        let goal = model.targets?.goal ?? .eatBetter
        VStack(alignment: .leading, spacing: 8) {
            Text(ScreenLines.eatNow).textRole(.headline).foregroundStyle(Palette.ink)
            switch state {
            case .suggest(let list) where list.isEmpty: StateLine(text: ScreenLines.nothingFits)
            case .suggest(let list): rows(list)
            case .onTrack(let offer):
                StateLine(text: ScreenLines.onTrack)
                rows([offer].compactMap { $0 })
            case .limitReached(let kind, let offer):
                StateLine(text: Words.limitReached(kind, goal: goal))
                rows([offer].compactMap { $0 })
            case .caloriesDone(let offer):
                StateLine(text: Words.limitReached(.energy, goal: goal))
                rows([offer].compactMap { $0 })
            case .off, .addFoods: EmptyView()
            }
        }
    }

    private struct Idea: Identifiable {
        let pick: NowCandidate
        var id: FoodRef { pick.food.id }
    }

    @ViewBuilder private func rows(_ picks: [NowCandidate]) -> some View {
        if !picks.isEmpty {
            RowList(items: picks.map(Idea.init)) { idea in
                AdaptiveStack(spacing: 8) {
                    FoodRow(food: idea.pick.food, detail: detail(idea.pick))
                    Button("Ate it") {
                        model.log(idea.pick.food, grams: idea.pick.grams, via: "fridge")
                        dismiss()
                    }
                    .buttonStyle(CapsuleButtonStyle())
                    .accessibilityLabel("Ate it: \(Words.short(idea.pick.food.name))")
                }
            }
        }
    }

    private func detail(_ pick: NowCandidate) -> String {
        let kcal = pick.food.per100g[.energyKcal].map { " · \(Words.number($0 * pick.grams / 100)) kcal" } ?? ""
        return Words.grams(pick.grams) + kcal
    }

    @ViewBuilder private var shopping: some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(ScreenLines.onYourList).textRole(.headline).foregroundStyle(Palette.ink)
                RowList(items: lines) { line in
                    let on = ticked.contains(line.id)
                    Button {
                        if on { ticked.remove(line.id) } else { ticked.insert(line.id) }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(on ? Palette.fibre : Palette.secondary)
                            Text(Words.shopping(line)).textRole(.body).foregroundStyle(Palette.ink)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 48)
                        .contentShape(.rect)
                    }
                    .disabled(saved)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
                if saved {
                    Label {
                        Text(ScreenLines.ticked).foregroundStyle(Palette.ink)
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.fibre)
                    }
                    .textRole(.headline)
                    .frame(minHeight: 50)
                } else {
                    Button(Words.tickOnList(ticked.count)) {
                        for line in lines where ticked.contains(line.id) { model.setGot(line, true) }
                        saved = true
                    }
                    .buttonStyle(FilledButtonStyle())
                    .disabled(ticked.isEmpty)
                }
            }
        }
    }

    private func taken(_ image: UIImage?) {
        guard let image, let data = PhotoResize.jpeg(image) else { return dismiss() }
        read(data)
    }

    private func read(_ photo: Data) {
        step = .reading
        Task {
            let answer = await model.readFridge(photo)
            guard step == .reading else { return }
            if case .found(let seen) = answer {
                lines = model.fridgeLines(seen)
                ticked = Set(lines.map(\.id))
                saved = false
            }
            step = .result(answer)
        }
    }
}
