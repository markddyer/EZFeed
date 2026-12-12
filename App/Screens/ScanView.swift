import EZFeedRules
import SwiftUI

/// Scan (Part 5, DR-6, DR-7): the camera reads a barcode; a known packet or one Open Food Facts has is saved in My
/// foods and the screen says so, with "Done", "Scan another" and "Log it" (owner, 9 Dec 2026: scanning had logged
/// every scanned food; logging is now its own tap). An unknown barcode offers "Photograph the label"; "Label photo"
/// also starts one with no barcode. A label is read by Claude (E32); with no signal it is saved as "Reading later"
/// (N12).
struct ScanView: View {
    enum Step: Equatable {
        case scanning
        case looking
        case notFound(barcode: String?)
        case nutritionPhoto(barcode: String?)
        case askIngredients(barcode: String?, nutrition: Data)
        case ingredientsPhoto(barcode: String?, nutrition: Data)
        case reading
        case later
        /// DR-34: the AI found no values, or 3 tries failed.
        case cantRead(barcode: String?)
        /// Saved in My foods; nothing logged. `already`: it was in My foods before this scan.
        case saved(Food, already: Bool)
        case check(Food)
    }

    /// Where a barcode lookup goes next. A found packet is saved (D94) but never logged here.
    static func step(after find: PacketFind, barcode: String, model: AppModel) -> Step {
        switch find {
        case .known(let record): .saved(record.food, already: true)
        case .found(let info): .saved(model.addPacket(info).food, already: false)
        case .notFound, .noSignal: .notFound(barcode: barcode)
        }
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var step: Step
    @State private var camera = CameraGate.state
    @State private var opened = Date()
    /// DR-34: a label photographed again; its new photos replace the old ones, so it is never saved twice.
    @State private var retake: FoodRecord?
    private let startedAsRetake: Bool

    /// `retake`: "Photograph again" on a label that can't be read; the camera opens at once.
    init(retake: FoodRecord? = nil) {
        _retake = State(initialValue: retake)
        _step = State(initialValue: retake.map { .nutritionPhoto(barcode: Self.barcode(of: $0)) } ?? .scanning)
        startedAsRetake = retake != nil
    }

    private static func barcode(of record: FoodRecord) -> String? {
        record.refKind == "packet" ? record.refValue : nil
    }

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .dayPage()
                .navigationTitle("Scan")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", systemImage: "xmark") { dismiss() }
                    }
                }
        }
        .task {
            opened = Date()
            camera = await CameraGate.ask() ? .allowed : .off
        }
    }

    @ViewBuilder private var content: some View {
        if camera == .off {
            CameraOffView()
        } else {
            switch step {
            case .scanning:
                scanning
            case .looking, .reading:
                VStack(spacing: 12) {
                    ProgressView()
                    if step == .reading { Text(ScreenLines.reading).textRole(.body).foregroundStyle(.quiet) }
                }
            case .notFound(let barcode):
                choices(ScreenLines.notFound) {
                    Button(ScreenLines.photographLabel) { step = .nutritionPhoto(barcode: barcode) }
                        .buttonStyle(FilledButtonStyle())
                    Button("Scan again") { step = .scanning }
                        .buttonStyle(OutlinedButtonStyle())
                }
            case .nutritionPhoto(let barcode):
                labelPhoto(back: "Back") { image in
                    guard let image else { return startedAsRetake ? dismiss() : (step = .scanning) }
                    step = .looking
                    Task {
                        guard let data = await LabelPhoto.jpeg(image) else {
                            step = .nutritionPhoto(barcode: barcode)
                            return
                        }
                        step = .askIngredients(barcode: barcode, nutrition: data)
                    }
                }
            case .askIngredients(let barcode, let nutrition):
                choices(ScreenLines.ingredients) {
                    Button("Photograph") { step = .ingredientsPhoto(barcode: barcode, nutrition: nutrition) }
                        .buttonStyle(FilledButtonStyle())
                    Button("Skip") { read(barcode: barcode, nutrition: nutrition, ingredients: nil) }
                        .buttonStyle(OutlinedButtonStyle())
                }
            case .ingredientsPhoto(let barcode, let nutrition):
                labelPhoto(back: "Skip") { image in
                    step = .reading
                    Task {
                        var ingredients: Data?
                        if let image { ingredients = await LabelPhoto.jpeg(image) }
                        read(barcode: barcode, nutrition: nutrition, ingredients: ingredients)
                    }
                }
            case .later:
                choices(ScreenLines.readingLater) {
                    Button("Done") { dismiss() }
                        .buttonStyle(FilledButtonStyle())
                }
            case .cantRead(let barcode):
                choices(ScreenLines.cantReadLabel) {
                    Button("Photograph again") { step = .nutritionPhoto(barcode: barcode) }
                        .buttonStyle(FilledButtonStyle())
                    Button("Done") { dismiss() }
                        .buttonStyle(OutlinedButtonStyle())
                }
            case .saved(let food, let already):
                saved(food, already: already)
            case .check(let food):
                CheckAndLogView(item: .new(food), startedAt: opened) { dismiss() }
            }
        }
    }

    private var scanning: some View {
        ZStack(alignment: .bottom) {
            if BarcodeScanner.canScan {
                BarcodeScanner { code in
                    guard step == .scanning else { return }
                    look(up: code)
                }
                .ignoresSafeArea()
            }
            Button(Words.labelWaiting, systemImage: "camera") { step = .nutritionPhoto(barcode: nil) }
                .buttonStyle(OutlinedButtonStyle())
                .background(.page, in: .rect(cornerRadius: 14))
                .padding(16)
        }
    }

    /// Our own camera screen on a phone; the photo library where there is no camera (the simulator).
    @ViewBuilder private func labelPhoto(back: String, taken: @escaping (UIImage?) -> Void) -> some View {
        if BarcodeScanner.canScan {
            LabelCamera(back: back, taken: taken)
        } else {
            PhotoTaker(taken: taken).ignoresSafeArea()
        }
    }

    private func choices<Buttons: View>(_ line: String, @ViewBuilder buttons: () -> Buttons) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(line).textRole(.answer).foregroundStyle(Palette.ink)
            buttons()
            Spacer()
        }
        .padding(16)
    }

    /// "Saved to My foods." with the food, then Done; "Log it" is a separate, second choice.
    private func saved(_ food: Food, already: Bool) -> some View {
        let record = model.savedFood(for: food.id)
        let unclear = (record?.unclearNutrients ?? []).compactMap(Nutrient.init(rawValue:))
        return VStack(alignment: .leading, spacing: 12) {
            Label {
                Text(already ? ScreenLines.alreadySaved : ScreenLines.saved).foregroundStyle(Palette.ink)
            } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.fibre)
            }
            .textRole(.headline)
            VStack(alignment: .leading, spacing: 4) {
                FoodName(food: food, role: .answer)
                if let record {
                    Text(Words.source(record)).textRole(.detail).foregroundStyle(.quiet)
                }
            }
            if !unclear.isEmpty { WarningLine(text: Words.unclear(unclear)) }
            Button("Done") { dismiss() }
                .buttonStyle(FilledButtonStyle())
            AdaptiveStack {
                Button("Scan another") {
                    opened = Date()
                    step = .scanning
                }
                .buttonStyle(OutlinedButtonStyle())
                Button("Log it") { step = .check(record?.food ?? food) }
                    .buttonStyle(OutlinedButtonStyle())
            }
            Spacer()
        }
        .padding(16)
    }

    private func look(up code: String) {
        step = .looking
        Task {
            step = Self.step(after: await model.findPacket(barcode: code), barcode: code, model: model)
        }
    }

    private func read(barcode: String?, nutrition: Data, ingredients: Data?) {
        step = .reading
        Task {
            switch await model.readLabel(barcode: barcode, photo: nutrition, ingredients: ingredients, into: retake) {
            case .read(let record): step = .saved(record.food, already: false)
            case .later: step = .later
            case .unreadable(let record):
                retake = record
                step = .cantRead(barcode: barcode)
            }
        }
    }
}

/// DR-11, step 2: the camera stays open and scans one barcode after another, with a running count and "Done".
struct ScanLoopView: View {
    @Environment(AppModel.self) private var model
    @State private var camera = CameraGate.state
    @State private var seen: Set<String> = []
    @State private var added = 0
    @State private var missed = false
    let done: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if camera == .off {
                CameraOffView()
            } else if BarcodeScanner.canScan {
                BarcodeScanner { code in
                    guard !seen.contains(code) else { return }
                    seen.insert(code)
                    Task { await add(code) }
                }
                .ignoresSafeArea(edges: .top)
            } else {
                Spacer()
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(Words.scanned(added)).textRole(.headline).foregroundStyle(Palette.ink)
                        .contentTransition(.numericText())
                    if missed { Text(ScreenLines.notFound).textRole(.detail).foregroundStyle(.quiet) }
                }
                Button("Done", action: done).buttonStyle(FilledButtonStyle())
            }
            .padding(16)
            .background(.page)
        }
        .dayPage()
        .task { camera = await CameraGate.ask() ? .allowed : .off }
    }

    private func add(_ code: String) async {
        switch await model.findPacket(barcode: code) {
        case .known:
            added += 1
            missed = false
        case .found(let info):
            model.addPacket(info)
            added += 1
            missed = false
        case .notFound, .noSignal:
            missed = true
        }
    }
}
