import EZFeedAI
import EZFeedRules
import SwiftUI

/// "New this week" (DR-4, DR-8, approved mockup panels 3 and 4): the weekly hunt's ideas, each with its reason and
/// "Copy". In the Food tab, and on the open Today's right half. Nothing while the hunt is off.
struct NewThisWeekSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    /// Opens a copied recipe.
    let open: (UUID) -> Void
    @State private var copying: CopyStart?
    @State private var previewing: HuntIdea?

    var body: some View {
        if let new = model.newThisWeek {
            VStack(alignment: .leading, spacing: 8) {
                Text(Words.newThisWeek(new)).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                if !new.ideas.isEmpty {
                    RowList(items: new.ideas) { row($0) }
                }
                if new.first, model.hunt.problem != .badKey { StateLine(text: ScreenLines.firstIdeas) }
                if model.hunt.problem == .badKey {
                    StateLine(text: ScreenLines.huntKey, symbol: "exclamationmark.circle")
                } else if new.nothingNew {
                    StateLine(text: ScreenLines.noNewIdeas)
                }
            }
            .sheet(item: $copying) { start in
                RecipeCopyView(link: start.link, startNow: true, opened: open)
            }
            .sheet(item: $previewing) { IdeaPreview(idea: $0, opened: open) }
        }
    }

    private func row(_ idea: HuntIdea) -> some View {
        let copied = URL(string: idea.link).flatMap(model.recipe(forLink:))
        // DR-22: at the accessibility text sizes the button sits under the words, so no word is broken.
        return AdaptiveStack(spacing: 12) {
            // Owner, 11 Dec 2026: a tap on the idea shows it before it is copied.
            Button {
                if let copied { open(copied.id) } else { previewing = idea }
            } label: {
                HStack(spacing: 12) {
                    if !textSize.isAccessibilitySize { FoodThumb(name: idea.name) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(idea.name).textRole(.headline).foregroundStyle(Palette.ink)
                        HStack(spacing: 4) {
                            Text(idea.reason.isEmpty ? Words.site(idea.link) : idea.reason)
                            Image(systemName: "chevron.right").imageScale(.small)
                        }
                        .textRole(.detail).foregroundStyle(.quiet)
                    }
                    .multilineTextAlignment(.leading)
                    if !textSize.isAccessibilitySize { Spacer(minLength: 8) }
                }
                .frame(minHeight: 48)
                .contentShape(.rect)
            }
            .accessibilityLabel((copied == nil ? ScreenLines.preview + " " : "") + idea.name)
            .accessibilityValue(idea.reason)
            // E19: the owner's tap copies it. E16: a copied one opens.
            Button(copied == nil ? ScreenLines.copy : ScreenLines.open) {
                if let copied { open(copied.id) } else { copying = CopyStart(link: idea.link) }
            }
            .buttonStyle(CapsuleButtonStyle())
            .fixedSize()
            .frame(minHeight: 44)
            .accessibilityLabel((copied == nil ? ScreenLines.copy : ScreenLines.open) + " " + idea.name)
        }
        .padding(.vertical, 4)
        .frame(minHeight: 56)
    }
}

/// Owner, 11 December 2026: an idea's photo, time, servings, ingredients and method, as its page gives them, before
/// "Copy". The figures here are the page's; the app's own come with the copy (N1).
struct IdeaPreview: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let idea: HuntIdea
    /// Opens the copied recipe.
    let opened: (UUID) -> Void

    @State private var page: PageRecipe?
    @State private var photo: Data?
    @State private var problem: DownloadProblem?
    @State private var copying = false

    var body: some View {
        if copying {
            // E19: the owner's tap on "Copy" here starts it, in the same sheet.
            RecipeCopyView(link: idea.link, startNow: true, opened: opened)
        } else {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if let photo { RecipeBanner(data: photo) }
                        header
                        if let page {
                            content(page)
                        } else if let problem {
                            StateLine(text: Words.preview(problem), symbol: "exclamationmark.circle")
                        } else {
                            ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                        }
                    }
                    .padding(16)
                }
                .dayPage()
                .safeAreaInset(edge: .bottom) { copyButton }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", systemImage: "xmark") { dismiss() }
                    }
                }
            }
            .presentationBackground(.page)
            .task { await load() }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(idea.name).textRole(.answer).foregroundStyle(Palette.ink).onPage().accessibilityAddTraits(.isHeader)
            if let link = URL(string: idea.link) {
                Link(destination: link) {
                    Label(Words.site(idea.link), systemImage: "arrow.up.right").labelStyle(TrailingIcon())
                }
                .textRole(.detail)
                .foregroundStyle(Palette.action)
                .colouredOnPage()
            }
        }
    }

    @ViewBuilder private func content(_ page: PageRecipe) -> some View {
        let chips = Words.previewChips(page)
        if !chips.isEmpty {
            FlowChips { ForEach(chips, id: \.self) { Chip(text: $0) } }
        }
        VStack(alignment: .leading, spacing: 8) {
            Text(ScreenLines.ingredients).textRole(.sectionTitle).foregroundStyle(Palette.ink)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(page.ingredients.enumerated()), id: \.offset) { _, line in
                    Text(line).textRole(.body).foregroundStyle(Palette.ink)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface(padding: 14)
        }
        if !page.method.isEmpty { RecipeMethod(steps: page.method) }
    }

    private var copyButton: some View {
        let copied = URL(string: idea.link).flatMap(model.recipe(forLink:))
        return Button(copied == nil ? ScreenLines.copyRecipe : ScreenLines.open) {
            if let copied {
                dismiss()
                opened(copied.id)
            } else {
                copying = true
            }
        }
        .buttonStyle(FilledButtonStyle())
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.page)
    }

    private func load() async {
        guard page == nil else { return }
        switch await model.preview(idea) {
        case .success(let read):
            page = read
            photo = await model.previewPhoto(read)
        case .failure(let found): problem = found
        }
    }
}

/// Me > Weekly hunt (N13 route 2, owner's choice C): the owner pastes the key to turn it on. The key is never shown
/// again.
struct HuntSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var key = ""
    @State private var working = false
    @State private var line: String?

    /// The Console page where the owner makes a key for the EZFeed workspace.
    static let keysPage = URL(string: "https://platform.claude.com/keys/api-keys")!

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if model.huntOn {
                    HStack {
                        Text("Next hunt").foregroundStyle(Palette.ink)
                        Spacer()
                        Text(model.targetsOff == nil ? ScreenLines.huntTime : ScreenLines.huntPaused)
                            .foregroundStyle(.quiet)
                    }
                    .textRole(.body)
                    .frame(minHeight: 50)
                    .surface(padding: 14)
                }
                if !model.huntOn || model.hunt.problem == .badKey { keyField }
                if working {
                    ProgressView()
                } else if let line = line ?? model.hunt.problem.map(Words.hunt) {
                    StateLine(text: line, symbol: "exclamationmark.circle")
                }
                if model.huntOn {
                    Button(ScreenLines.turnOff, role: .destructive) {
                        run { await model.turnOffHunt().map { $0 == .badKey ? ScreenLines.turnOffThere : Words.hunt($0) } }
                    }
                    .buttonStyle(OutlinedButtonStyle())
                    .disabled(working)
                }
            }
            .padding(16)
        }
        .dayPage()
        .navigationTitle(ScreenLines.weeklyHunt)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var keyField: some View {
        SecureField("Anthropic key", text: $key)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .textRole(.body)
            .padding(.horizontal, 12)
            .frame(minHeight: 50)
            .background(.box, in: .rect(cornerRadius: 14))
            .disabled(working)
        Button(ScreenLines.turnOn) {
            run {
                let problem = await model.turnOnHunt(key: key)
                if problem == nil { key = "" }
                return problem.map(Words.hunt)
            }
        }
        .buttonStyle(FilledButtonStyle())
        .disabled(working || key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        Link(ScreenLines.makeKey, destination: Self.keysPage)
            .textRole(.body)
            .tint(Palette.action)
            .frame(minHeight: 44)
    }

    private func run(_ action: @escaping () async -> String?) {
        working = true
        line = nil
        Task {
            line = await action()
            working = false
        }
    }
}

extension Words {
    /// N13: fewer than 5 new ones: "3 new this week".
    static func newThisWeek(_ new: NewThisWeek) -> String {
        let count = new.ideas.count
        return count > 0 && count < Hunt.shown && !new.nothingNew ? "\(count) new this week" : "New this week"
    }

    static func hunt(_ problem: HuntProblem) -> String {
        switch problem {
        case .noSignal: "No signal."
        case .badKey: "Key not accepted."
        case .failed: "Didn't work. Try again."
        }
    }

    static func preview(_ problem: DownloadProblem) -> String {
        problem == .noSignal ? "No signal." : "Can't show this page."
    }

    /// What the page says: "45 min", "Serves 4", "Page says 412 kcal".
    static func previewChips(_ page: PageRecipe) -> [String] {
        let added = (page.prepMinutes ?? 0) + (page.cookMinutes ?? 0)
        let total = page.totalMinutes ?? 0
        return [duration(total > 0 ? total : added), page.servings.map(serves),
                PageFigures.read(page.nutrition, pageText: "").perServing[.energyKcal]
                    .map { "\(ScreenLines.pageSays) \(amount($0, .energyKcal))" }].compactMap { $0 }
    }

    /// "45 min"; from 90 minutes "1 h 30 min".
    static func duration(_ minutes: Int) -> String? {
        guard minutes > 0 else { return nil }
        guard minutes >= 90 else { return "\(minutes) min" }
        return "\(minutes / 60) h" + (minutes % 60 == 0 ? "" : " \(minutes % 60) min")
    }

    static var huntLinesForTests: [String] {
        let one = HuntIdea(link: "https://example.com/a", name: "Made-up soup", reason: "One pot")
        return [newThisWeek(NewThisWeek(ideas: [one], first: false, nothingNew: false)),
                newThisWeek(NewThisWeek(ideas: [], first: true, nothingNew: false)),
                hunt(.noSignal), hunt(.badKey), hunt(.failed(500)), preview(.noSignal), preview(.blocked)]
            + previewChips(PageRecipe(name: "Made-up soup", servings: 4, totalMinutes: 95, nutrition: ["calories": "412 kcal"]))
            + ScreenLines.huntLines
    }
}

extension ScreenLines {
    static let firstIdeas = "First ideas Sunday."
    static let noNewIdeas = "No new ideas this week."
    static let huntKey = "Hunt key not accepted. See Me."
    static let copy = "Copy"
    static let open = "Open"
    static let preview = "Preview"
    static let weeklyHunt = "Weekly hunt"
    static let huntTime = "Sunday 16:00"
    static let huntPaused = "Paused"
    static let turnOn = "Turn on"
    static let turnOff = "Turn off"
    static let turnOffThere = "Turn it off at Anthropic too."
    static let makeKey = "Make a key"
    // Owner, 11 Dec 2026: foods the hunt leaves out, softer than the "never" list.
    static let notKeenOn = "Not keen on"
    static let neverList = "Never list"

    static let huntLines = [firstIdeas, noNewIdeas, huntKey, copy, open, preview, weeklyHunt, huntTime, huntPaused, turnOn, turnOff,
                            turnOffThere, makeKey, notKeenOn, neverList]
}
