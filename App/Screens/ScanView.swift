import EZFeedRules
import SwiftUI

/// Scan (Part 5, DR-6, DR-7): the camera reads a barcode; a known packet or one Open Food Facts has opens Check and
/// log. An unknown barcode offers "Photograph the label"; "Label photo" also starts one with no barcode. A label is
/// read by Claude (E32); with no signal it is saved as "Reading later" (N12).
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
        case check(Food)
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.scanning
    @State private var camera = CameraGate.state
    @State private var opened = Date()

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.background.ignoresSafeArea())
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
                    if step == .reading { Text(ScreenLines.reading).textRole(.body).foregroundStyle(Palette.secondary) }
                }
            case .notFound(let barcode):
                choices(ScreenLines.notFound) {
                    Button(ScreenLines.photographLabel) { step = .nutritionPhoto(barcode: barcode) }
                        .buttonStyle(FilledButtonStyle())
                    Button("Scan again") { step = .scanning }
                        .buttonStyle(OutlinedButtonStyle())
                }
            case .nutritionPhoto(let barcode):
                PhotoTaker { image in
                    guard let image, let data = PhotoResize.jpeg(image) else {
                        step = .scanning
                        return
                    }
                    step = .askIngredients(barcode: barcode, nutrition: data)
                }
                .ignoresSafeArea()
            case .askIngredients(let barcode, let nutrition):
                choices(ScreenLines.ingredients) {
                    Button("Photograph") { step = .ingredientsPhoto(barcode: barcode, nutrition: nutrition) }
                        .buttonStyle(FilledButtonStyle())
                    Button("Skip") { read(barcode: barcode, nutrition: nutrition, ingredients: nil) }
                        .buttonStyle(OutlinedButtonStyle())
                }
            case .ingredientsPhoto(let barcode, let nutrition):
                PhotoTaker { image in
                    read(barcode: barcode, nutrition: nutrition, ingredients: image.flatMap { PhotoResize.jpeg($0) })
                }
                .ignoresSafeArea()
            case .later:
                choices(ScreenLines.readingLater) {
                    Button("Done") { dismiss() }
                        .buttonStyle(FilledButtonStyle())
                }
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
                .padding(16)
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

    private func look(up code: String) {
        step = .looking
        Task {
            switch await model.findPacket(barcode: code) {
            case .known(let record):
                step = .check(record.food)
            case .found(let info):
                step = .check(model.addPacket(info).food)
            case .notFound, .noSignal:
                step = .notFound(barcode: code)
            }
        }
    }

    private func read(barcode: String?, nutrition: Data, ingredients: Data?) {
        step = .reading
        Task {
            switch await model.readLabel(barcode: barcode, photo: nutrition, ingredients: ingredients) {
            case .read(let record): step = .check(record.food)
            case .later: step = .later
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
                    if missed { Text(ScreenLines.notFound).textRole(.detail).foregroundStyle(Palette.secondary) }
                }
                Button("Done", action: done).buttonStyle(FilledButtonStyle())
            }
            .padding(16)
            .background(Palette.background)
        }
        .background(Palette.background.ignoresSafeArea())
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
