import EZFeedAI
import EZFeedRules
import SwiftUI

/// "New this week" (DR-4, DR-31, DR-33): the weekly hunt's ideas as big cards that scroll sideways, each with its
/// reason and "Save". Only whole cards show, with arrows and dots under them. Nothing while the hunt is off.
struct NewThisWeekSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    /// Opens a copied recipe.
    let open: (UUID) -> Void
    @State private var copying: CopyStart?
    @State private var previewing: HuntIdea?
    /// Each idea's photo from its page, by link.
    @State private var photos: [String: UIImage] = [:]
    /// The first card on the screen, by link.
    @State private var shown: String?
    @State private var width: CGFloat = 0

    /// DR-33: whole cards across the column. One on the closed phone, two in the laptop pose, four across the open
    /// phone (an even number round the fold, as the HIG asks). Owner, 11 Dec 2026: never half a card.
    static func across(_ width: CGFloat) -> Int { width >= 760 ? 4 : width >= 520 ? 2 : 1 }

    var body: some View {
        if let new = model.newThisWeek {
            VStack(alignment: .leading, spacing: 10) {
                Text(Words.newThisWeek(new)).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                if !new.ideas.isEmpty {
                    if textSize.isAccessibilitySize {
                        VStack(spacing: 12) { ForEach(new.ideas) { card($0, photo: 180) } }
                    } else {
                        cards(new.ideas)
                    }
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
            .task(id: new.ideas.map(\.link)) { await loadPhotos(new.ideas) }
        }
    }

    private func cards(_ ideas: [HuntIdea]) -> some View {
        let across = Self.across(width)
        return VStack(spacing: 8) {
            // To the column's own edges, not further: never under the tab bar (D12, DR-8). Scrolling cards may cross
            // the fold (Apple, Duo design talk).
            // The gap is wider than the page's edge (16), so no strip of the next card shows.
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 20) {
                    ForEach(ideas) {
                        card($0, photo: across == 1 ? 180 : 128)
                            .containerRelativeFrame(.horizontal, count: across, spacing: 20)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned(limitBehavior: across == 1 ? .alwaysByOne : .automatic))
            .scrollPosition(id: $shown, anchor: .leading)
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .sidewaysRow()
            if ideas.count > across { pager(ideas, across: across) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// DR-33 (owner, 11 Dec 2026): arrows, so it is clear the cards move; a dot for each place.
    private func pager(_ ideas: [HuntIdea], across: Int) -> some View {
        let places = ideas.count - across + 1
        let at = min(ideas.firstIndex { $0.id == shown } ?? 0, places - 1)
        return HStack(spacing: 12) {
            arrow(ScreenLines.previousIdea, "chevron.left", on: at > 0) { go(to: ideas[at - 1].id) }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                ForEach(0..<places, id: \.self) { place in
                    Capsule()
                        .fill(Palette.ink.opacity(place == at ? 1 : 0.25))
                        .frame(width: place == at ? 18 : 7, height: 7)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(Words.place(at + 1, of: places))
            Spacer(minLength: 0)
            arrow(ScreenLines.nextIdea, "chevron.right", on: at < places - 1) { go(to: ideas[at + 1].id) }
        }
        .animation(.smooth, value: at)
    }

    private func arrow(_ name: String, _ symbol: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(name, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            .textRole(.headline)
            .foregroundStyle(Palette.ink)
            .frame(width: 44, height: 44)
            .background(.box, in: .circle)
            .contentShape(.circle)
            .disabled(!on)
            .opacity(on ? 1 : 0.35)
    }

    private func go(to link: String) {
        withAnimation(.smooth) { shown = link }
    }

    /// One at a time, so the cards fill in as each photo comes.
    private func loadPhotos(_ ideas: [HuntIdea]) async {
        for idea in ideas where photos[idea.link] == nil {
            guard !Task.isCancelled else { return }
            if let data = await model.ideaPhoto(idea), let image = PhotoTiles.image(idea.link, data: data, pixels: 900) {
                withAnimation(.smooth) { photos[idea.link] = image }
            }
        }
    }

    /// A copied idea has its own saved photo; else the one from its page.
    private func photo(_ idea: HuntIdea, copied: RecipeRecord?) -> UIImage? {
        if let copied, let data = copied.photo { return PhotoTiles.image(copied.id, data: data, pixels: 900) }
        return photos[idea.link]
    }

    private func card(_ idea: HuntIdea, photo height: CGFloat) -> some View {
        let copied = URL(string: idea.link).flatMap(model.recipe(forLink:))
        return VStack(alignment: .leading, spacing: 0) {
            // Owner, 11 Dec 2026: a tap on the idea shows it before it is copied.
            Button {
                if let copied { open(copied.id) } else { previewing = idea }
            } label: {
                VStack(alignment: .leading, spacing: 12) {
                    WidePicture(photo: photo(idea, copied: copied), name: idea.name, height: height)
                    Text(idea.name).textRole(.headline).foregroundStyle(Palette.ink)
                        // The cards stay as high as each other.
                        .lineLimit(textSize.isAccessibilitySize ? 8 : 2, reservesSpace: !textSize.isAccessibilitySize)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 14)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel((copied == nil ? ScreenLines.preview + " " : "") + idea.name)
            .accessibilityValue(idea.reason)
            AdaptiveStack(spacing: 10) {
                Text(idea.reason.isEmpty ? Words.site(idea.link) : idea.reason)
                    .textRole(.detail).foregroundStyle(.quiet)
                    .lineLimit(textSize.isAccessibilitySize ? nil : 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // E19: the owner's tap copies it. E16: a copied one opens.
                Button(copied == nil ? ScreenLines.save : ScreenLines.open) {
                    if let copied { open(copied.id) } else { copying = CopyStart(link: idea.link) }
                }
                .buttonStyle(CapsuleButtonStyle())
                .fixedSize()
                .accessibilityLabel((copied == nil ? ScreenLines.save : ScreenLines.open) + " " + idea.name)
            }
            .frame(minHeight: 44)
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, 12)
        }
        .clipShape(.rect(cornerRadius: 22))
        .surface(padding: 0)
    }
}

/// Owner, 11 December 2026: an idea's photo, time, servings, ingredients and method, as its page gives them, before
/// "Save". The figures here are the page's; the app's own come with the copy (N1).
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
                .foregroundStyle(Palette.link)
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
        return Button(copied == nil ? ScreenLines.save : ScreenLines.open) {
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
        SubPage(title: ScreenLines.weeklyRecipes) {
            Group {
                if model.huntOn {
                    HStack {
                        Text("Next hunt").foregroundStyle(Palette.ink)
                        Spacer()
                        Text(model.targetsOff == nil ? ScreenLines.huntTime : ScreenLines.huntPaused)
                            .foregroundStyle(.quiet)
                    }
                    .textRole(.body)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 52)
                    .surface(padding: 0)
                }
                // N17: the phone's own ideas from BBC Good Food. No key, no AI, no cost.
                Toggle(ScreenLines.siteIdeas, isOn: Binding(get: { model.siteIdeasOn },
                                                            set: { model.setSiteIdeas(on: $0) }))
                    .textRole(.body)
                    .foregroundStyle(Palette.ink)
                    .tint(Palette.action)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 52)
                    .surface(padding: 0)
                // Only the hunt uses this list (owner, 11 December 2026).
                NavigationLink(value: MeRoute.notKeen) {
                    MeLine(title: ScreenLines.notKeenOn, value: "\(model.dislikeList.words.count)")
                }
                .buttonStyle(.plain)
                .surface(padding: 0)
                // A build without the hunt's ID has no hunt to turn on.
                if model.hunt.deployment != nil, !model.huntOn || model.hunt.problem == .badKey { keyField }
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
        }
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

    /// DR-33: where the new cards are, for VoiceOver: "2 of 5".
    static func place(_ place: Int, of places: Int) -> String { "\(place) of \(places)" }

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
    static let save = "Save"
    static let open = "Open"
    static let preview = "Preview"
    static let weeklyRecipes = "Weekly recipes"
    static let huntTime = "Sunday 16:00"
    static let huntPaused = "Paused"
    static let turnOn = "Turn on"
    static let turnOff = "Turn off"
    static let turnOffThere = "Turn it off at Anthropic too."
    static let makeKey = "Make a key"
    // Owner, 11 Dec 2026: foods the hunt leaves out, softer than the "never" list.
    static let notKeenOn = "Not keen on"
    static let neverList = "Never list"
    // DR-33: the arrows under the new cards (VoiceOver names; the arrows show no words).
    static let previousIdea = "Previous idea"
    static let nextIdea = "Next idea"
    // N17: the switch in Me > Weekly recipes. The site's own name.
    static let siteIdeas = "BBC Good Food"

    static let huntLines = [firstIdeas, noNewIdeas, huntKey, save, open, preview, weeklyRecipes, huntTime, huntPaused, turnOn, turnOff,
                            turnOffThere, makeKey, notKeenOn, neverList, previousIdea, nextIdea, siteIdeas]
}
