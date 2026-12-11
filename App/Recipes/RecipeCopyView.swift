import SwiftUI

/// Part 6, DR-10: "Paste a link". The four steps tick off in place; a copy that made no recipe shows its one line
/// (E13) and "Try again". A link copied before opens the existing copy (E16).
struct RecipeCopyView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// A link to start with ("Try again" on a shared page's note).
    var link = ""
    /// "Copy" on a weekly idea: that tap starts the copy (E19), so there is no second one.
    var startNow = false
    /// Opens the copied (or existing) recipe.
    let opened: (UUID) -> Void

    @State private var text = ""
    @State private var running = false
    @State private var step: CopyStep?
    @State private var problem: CopyProblem?
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text(ScreenLines.pasteLink).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                HStack(spacing: 8) {
                    TextField("https://", text: $text)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit(copy)
                        .focused($typing)
                        .textRole(.body)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 50)
                        .background(.box, in: .rect(cornerRadius: 14))
                    // The system's Paste button reads the clipboard without the "Allow Paste" question.
                    PasteButton(payloadType: String.self) { strings in
                        if let first = strings.first { text = first }
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.roundedRectangle(radius: 14))
                    .tint(Palette.action)
                }
                .disabled(running)
                if running {
                    steps
                } else if let problem {
                    StateLine(text: Words.copyProblem(problem), symbol: "exclamationmark.circle")
                }
                Spacer(minLength: 0)
                Button(problem == nil ? ScreenLines.copyRecipe : ScreenLines.tryAgain, action: copy)
                    .buttonStyle(FilledButtonStyle())
                    .disabled(running || text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(16)
            .placePage()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .halfSheet()
        .onAppear {
            text = link
            typing = link.isEmpty
            if startNow, step == nil, problem == nil { copy() }
        }
    }

    /// DR-10: Downloading, Reading, Checking, Matching; each ticks off in place.
    private var steps: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(CopyStep.allCases, id: \.self) { item in
                HStack(spacing: 10) {
                    Group {
                        if let step, item.rawValue < step.rawValue {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.fibre)
                        } else if item == step {
                            ProgressView()
                        } else {
                            Image(systemName: "circle").foregroundStyle(Palette.edge)
                        }
                    }
                    .frame(width: 24)
                    Text(Words.copyStep(item)).textRole(.body)
                        .foregroundStyle(.quiet(when: item.rawValue > (step?.rawValue ?? -1), else: Palette.ink))
                }
                .accessibilityElement(children: .combine)
            }
        }
        .smoothChange(step)
    }

    private func copy() {
        let link = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !running, !link.isEmpty else { return }
        typing = false
        running = true
        problem = nil
        step = .downloading
        // Not tied to this sheet: a copy goes on if the sheet is closed (it is saved before the check, N12).
        Task {
            let outcome = await model.copyRecipe(link: link) { step = $0 }
            running = false
            step = nil
            switch outcome {
            case .copied(let record), .existing(let record):
                dismiss()
                opened(record.id)
            case .failed(let failure):
                problem = failure
            }
        }
    }
}
