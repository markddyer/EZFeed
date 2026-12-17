import EZFeedRules
import SwiftUI

/// The pages of Me (DR-5, DR-31): each row opens one of them.
enum MeRoute: String, Hashable {
    case goal, targets, aboutMe, eatingTimes, foodRules, weeklyRecipes, settings, aiUse

    @MainActor @ViewBuilder var page: some View {
        switch self {
        case .goal: SubPage(title: ScreenLines.goal) { GoalPage() }
        case .targets: SubPage(title: ScreenLines.dailyTargets) { TargetsPage() }
        case .aboutMe: SubPage(title: ScreenLines.aboutMe) { AboutMePage() }
        case .eatingTimes: SubPage(title: ScreenLines.eatingTimes) { EatingTimesPage() }
        case .foodRules: FoodRulesPage()
        case .weeklyRecipes: HuntSettingsView()
        case .settings: SubPage(title: ScreenLines.settings) { SettingsPage() }
        case .aiUse: AIUseView()
        }
    }
}

/// Me (DR-5, DR-31): opened from Today. Rows with coloured pictures, each opening its own page, so no page is long.
struct MeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let days = model.loggedDays
        PageColumn(top: PageTitle.topUnderBar) {
            PageTitle(title: ScreenLines.me, line: days.of > 0 ? "Logged days: \(days.count) of \(days.of)" : nil)
            if model.backupOff { WarningLine(text: ScreenLines.backupOff) }
            if let line = model.expiryLine { WarningLine(text: line) }
            box {
                link(.goal, ScreenLines.goal, "heart.fill", 0xC8431F, value: model.targets.map { Words.goal($0.goal) })
                RowLine(inset: 64)
                if model.targets != nil {
                    link(.targets, ScreenLines.dailyTargets, "chart.bar.fill", 0x1F6FC5)
                    RowLine(inset: 64)
                }
                link(.aboutMe, ScreenLines.aboutMe, "person.fill", 0x6B4DE6)
                RowLine(inset: 64)
                link(.eatingTimes, ScreenLines.eatingTimes, "clock", 0x0B7F86)
            }
            box {
                // DR-39: both of the owner's lists on one page. My foods is on the Recipes tab.
                link(.foodRules, ScreenLines.foodRules, "hand.raised.fill", 0x1B7D44,
                     value: "\(model.neverList.words.count + model.dislikeList.words.count)")
                RowLine(inset: 64)
                // N13 route 2: the hunt is on once the owner has pasted the key. N17: BBC Good Food needs no key.
                link(.weeklyRecipes, ScreenLines.weeklyRecipes, "sparkles", 0xC2347E,
                     value: model.huntOn || model.siteIdeasOn ? "On" : "Off")
                RowLine(inset: 64)
                link(.settings, ScreenLines.settings, "gearshape.fill", 0x5C6178)
            }
            if let line = UseCheck.line(model.medianLogSeconds) {
                Text(line).textRole(.detail).foregroundStyle(.quiet)
            }
        }
        .dayPage(topFood: true)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func box<Rows: View>(@ViewBuilder _ rows: () -> Rows) -> some View {
        VStack(spacing: 0, content: rows).surface(padding: 0)
    }

    private func link(_ route: MeRoute, _ title: String, _ symbol: String, _ colour: UInt32, value: String? = nil)
        -> some View {
        NavigationLink(value: route) { MeLine(title: title, value: value, symbol: symbol, colour: Color(hex: colour)) }
            .buttonStyle(.plain)
    }
}

/// One row of Me: a white picture on a coloured square, its name, its value.
struct MeLine: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let title: String
    var value: String?
    var symbol: String?
    var colour: Color = .clear

    var body: some View {
        HStack(spacing: 14) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(colour, in: .rect(cornerRadius: 10))
                    .accessibilityHidden(true)
            }
            AdaptiveStack(spacing: 8) {
                Text(title).textRole(.headline).foregroundStyle(Palette.ink)
                if !textSize.isAccessibilitySize { Spacer(minLength: 0) }
                if let value { Text(value).textRole(.detail).foregroundStyle(.quiet) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").foregroundStyle(.quiet)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 52)
        .contentShape(.rect)
    }
}

/// The goal, its aim and range, and the need it comes from (CEO-13, N5).
struct GoalPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(Goal.allCases.enumerated()), id: \.element) { index, goal in
                let chosen = model.profile?.goal == goal.rawValue
                Button { model.editProfile { $0.goal = goal.rawValue } } label: {
                    HStack {
                        Text(Words.goal(goal)).textRole(.headline).foregroundStyle(Palette.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if chosen { Image(systemName: "checkmark").textRole(.headline).foregroundStyle(Palette.link) }
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 52)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
                if index < Goal.allCases.count - 1 { RowLine(inset: 14) }
            }
        }
        .surface(padding: 0)
        if let off = model.targetsOff { StateLine(text: Words.targetsOff(off)) }
        if let targets = model.targets {
            VStack(alignment: .leading, spacing: 6) {
                Text(Self.aim(targets)).textRole(.headline).foregroundStyle(Palette.ink)
                Text(Self.need(targets.need)).textRole(.detail).foregroundStyle(.quiet)
                if targets.goal == .loseWeight, targets.bmiAlreadyHealthy {
                    Text(ScreenLines.bmiHealthy).textRole(.detail).foregroundStyle(.quiet)
                }
                if let block = targets.switchedToEatBetter { CautionBadge(text: Words.switchedToEatBetter(block)) }
            }
            .surface()
        }
    }

    /// "Aim 1,900 kcal · range 1,900 to 2,050" (DR-5).
    static func aim(_ targets: DayTargets) -> String {
        let range = targets.energyAimKcal
        return "Aim \(Words.number(targets.energyKcal)) kcal · range \(Words.number(range.lowerBound)) to "
            + Words.number(range.upperBound)
    }

    /// "Need 2,150 kcal: watch, 14 days" or "Need 2,150 kcal: activity level" (CEO-13).
    static func need(_ need: EnergyNeed) -> String {
        let kcal = "Need \(Words.number(need.kcal)) kcal: "
        switch need.source {
        case .health(let goodDays, _): return kcal + "watch, \(goodDays) days"
        case .typedLevel: return kcal + "activity level"
        }
    }
}

/// Every daily target, with its source behind a tap (DR-5).
struct TargetsPage: View {
    @Environment(AppModel.self) private var model
    @State private var openSource: String?

    var body: some View {
        if let targets = model.targets { list(targets) }
    }

    private func list(_ targets: DayTargets) -> some View {
        var rows: [(name: String, value: String, source: String)] = [
            ("Energy", "\(Words.number(targets.energyKcal)) kcal", "SACN 2011 energy formula."),
            ("Protein", Words.amount(targets.proteinG, .proteinG),
             targets.goal == .moreProtein ? "1.2 g per kg (More protein)." : "UK reference: 0.75 g per kg."),
            ("Fibre", Words.amount(targets.fibreG, .fibreG), "SACN 2015: 30 g a day."),
        ]
        for nutrient in Nutrient.allCases {
            guard let value = targets.references[nutrient] else { continue }
            let source = nutrient == .vitaminDUg ? ScreenLines.vitaminD : "UK reference value (PHE 2016)."
            rows.append((Words.name(nutrient), Words.amount(value, nutrient), source))
        }
        let limits = targets.limits
        rows += [
            ("Salt", "under \(Words.amount(limits.saltG, .saltG))", "NHS: no more than 6 g."),
            ("Saturated fat", "under \(Words.amount(limits.saturatesG, .saturatesG))", "Under 10% of energy (SACN)."),
            ("Sugars", "under \(Words.amount(limits.sugarsG, .sugarsG))", "UK label reference: 90 g."),
            ("Vitamin A", "under 1.5 mg a day", "NHS: average over the week."),
            ("Iodine", "under \(Words.amount(limits.iodineUg, .iodineUg))", "SACN 2014 safe upper level."),
            ("Liver", "once a week", "NHS: high in vitamin A."),
            // N16: the aim (at least 1) and N3's limit.
            ("Oily fish", "\(limits.oilyFishAimPerWeek) to \(limits.oilyFishPerWeek) a week", "NHS advice."),
        ]
        // Owner, 9 Dec 2026 (A): "daily" answers "a day or a week?"; weekly rows say "a week".
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                Button {
                    withAnimation(.snappy) { openSource = openSource == row.name ? nil : row.name }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(row.name).textRole(.body).foregroundStyle(Palette.ink)
                            Spacer()
                            Text(row.value).textRole(.body).foregroundStyle(Palette.ink)
                        }
                        // DR-30: the source shows behind a tap, never repeated on every row.
                        if openSource == row.name {
                            Text(row.source).textRole(.small).foregroundStyle(.quiet)
                        }
                    }
                    .frame(minHeight: 50)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                if index < rows.count - 1 { RowLine() }
            }
        }
        .surface(padding: 14)
    }
}

/// What the targets are worked out from (CEO-3, CEO-6).
struct AboutMePage: View {
    @Environment(AppModel.self) private var model
    @State private var weightSheet = false

    var body: some View {
        VStack(spacing: 0) {
            Button { weightSheet = true } label: {
                row("Weight", value: model.ruleProfile.map { "\(Words.number($0.weightKg, digits: 1)) kg" } ?? "—",
                    note: model.weightFromHealth ? "from Apple Health" : nil, opens: true)
            }
            .buttonStyle(.plain)
            RowLine()
            row("Height", value: model.ruleProfile.map { "\(Words.number($0.heightCm)) cm" } ?? "—",
                note: model.heightFromHealth ? "from Apple Health" : nil)
            RowLine()
            row("Age", value: model.ageYears.map(String.init) ?? "—", note: nil)
            RowLine()
            row("Sex", value: model.ruleProfile.map { $0.sex == .female ? "Female" : "Male" } ?? "—", note: nil)
            RowLine()
            Picker("Activity", selection: model.profileBinding(\.activity)) {
                ForEach(ActivityLevel.allCases, id: \.rawValue) { Text(Words.activity($0)).tag($0.rawValue) }
            }
            .pickerStyle(.menu)
            .choiceRow("Activity")
            if model.ruleProfile?.sex == .female {
                RowLine()
                Toggle("Pregnant", isOn: model.profileBinding(\.pregnant)).frame(minHeight: 50)
                RowLine()
                Toggle("Breastfeeding", isOn: model.profileBinding(\.breastfeeding)).frame(minHeight: 50)
            }
        }
        .textRole(.body)
        .foregroundStyle(Palette.ink)
        .surface(padding: 14)
        .sheet(isPresented: $weightSheet) { WeightSheet() }
    }

    private func row(_ name: String, value: String, note: String?, opens: Bool = false) -> some View {
        HStack {
            Text(name).textRole(.body).foregroundStyle(Palette.ink)
            Spacer()
            VStack(alignment: .trailing, spacing: 0) {
                Text(value).textRole(.body).foregroundStyle(Palette.ink)
                if let note { Text(note).textRole(.small).foregroundStyle(.quiet) }
            }
            if opens { Image(systemName: "chevron.right").foregroundStyle(.quiet) }
        }
        .frame(minHeight: 50)
        .contentShape(.rect)
    }
}

private extension View {
    /// A picker in a box: its name on the left, its choice on the right.
    func choiceRow(_ name: String) -> some View {
        HStack {
            Text(name).textRole(.body).foregroundStyle(Palette.ink).accessibilityHidden(true)
            Spacer()
            self.labelsHidden().tint(Palette.link)
        }
        .frame(minHeight: 50)
    }
}

/// The eating window (N7) and when each meal time ends (DR-12).
struct EatingTimesPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            time("First meal", \.firstMealMinute)
            RowLine()
            time("Last meal", \.lastMealMinute)
            RowLine()
            time("Breakfast ends", \.breakfastEnds)
            RowLine()
            time("Lunch ends", \.lunchEnds)
            RowLine()
            time("Evening meal ends", \.eveningMealEnds)
        }
        .surface(padding: 14)
    }

    private func time(_ label: String, _ path: ReferenceWritableKeyPath<ProfileRecord, Int>) -> some View {
        DatePicker(label, selection: minutesBinding(path), displayedComponents: .hourAndMinute)
            .textRole(.body)
            .foregroundStyle(Palette.ink)
            .frame(minHeight: 50)
    }

    private func minutesBinding(_ path: ReferenceWritableKeyPath<ProfileRecord, Int>) -> Binding<Date> {
        let calendar = model.calendar
        let midnight = calendar.startOfDay(for: model.now)
        return Binding(
            get: { midnight.addingTimeInterval(Double(model.profile?[keyPath: path] ?? 0) * 60) },
            set: { date in
                let parts = calendar.dateComponents([.hour, .minute], from: date)
                model.editProfile { $0[keyPath: path] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0) }
            })
    }
}

/// Light or dark (DR-46), reminders (DR-12) and AI use (DR-28). The never list is in Me > Food rules (DR-39).
struct SettingsPage: View {
    @Environment(AppModel.self) private var model
    @AppStorage(Appearance.key) private var appearance = Appearance.auto

    var body: some View {
        VStack(spacing: 0) {
            // DR-46: "Auto" follows the phone.
            AdaptiveStack(spacing: 10) {
                Text(ScreenLines.appearance).textRole(.headline).foregroundStyle(Palette.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
                Picker(ScreenLines.appearance, selection: $appearance) {
                    ForEach(Appearance.allCases) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 230)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 52)
            RowLine(inset: 14)
            Toggle("Meal reminders", isOn: model.profileBinding(\.mealReminders))
                .textRole(.headline)
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 52)
            RowLine(inset: 14)
            // DR-28: AI cost lives here, not on the Me page itself.
            NavigationLink(value: MeRoute.aiUse) { MeLine(title: ScreenLines.aiUse) }.buttonStyle(.plain)
        }
        .surface(padding: 0)
    }
}

/// DR-39 (R17): one home for the owner's food rules. "Never" (D14): words that block a food everywhere it is
/// suggested; logging still works. "Not keen on" (owner, 11 December 2026): words the weekly ideas leave out as a main
/// ingredient.
struct FoodRulesPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        SubPage(title: ScreenLines.foodRules) {
            FoodWords(title: ScreenLines.neverList, name: "never", words: model.neverList.words, add: model.addNever,
                      remove: model.removeNever)
            FoodWords(title: ScreenLines.notKeenOn, name: "notKeen", words: model.dislikeList.words,
                      add: model.addDisliked, remove: model.removeDisliked)
        }
    }
}

extension AppModel {
    /// A profile value a control can change; every change is saved at once.
    func profileBinding<Value: Equatable>(_ path: ReferenceWritableKeyPath<ProfileRecord, Value>) -> Binding<Value> {
        Binding(
            get: { self.profile.map { $0[keyPath: path] } ?? ProfileRecord()[keyPath: path] },
            set: { value in self.editProfile { $0[keyPath: path] = value } })
    }
}

/// One list of food words on the Food rules page: its name, a box to add a word, and the words. A swipe removes one.
struct FoodWords: View {
    let title: String
    /// For the tap tests: "neverField", "notKeenField".
    let name: String
    let words: [String]
    let add: (String) -> Void
    let remove: (String) -> Void
    @State private var word = ""

    private struct Word: Identifiable { let id: String }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).textRole(.sectionTitle).foregroundStyle(Palette.ink)
            HStack {
                TextField("Food or ingredient", text: $word, prompt: .quiet("Food or ingredient"))
                    .submitLabel(.done)
                    .onSubmit(addWord)
                    .accessibilityLabel("\(title): food or ingredient")
                    .accessibilityIdentifier(name + "Field")
                Button("Add", action: addWord)
                    .buttonStyle(CapsuleButtonStyle())
                    .fixedSize()
                    .disabled(word.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityLabel("Add to \(title)")
            }
            .textRole(.body)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 54)
            .background(.box, in: .rect(cornerRadius: 16))
            if !words.isEmpty {
                RowList(items: words.map(Word.init), inset: 14) { word in
                    Text(word.id).textRole(.body).foregroundStyle(Palette.ink)
                        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                        .contentShape(.rect)
                        .swipeActions(allowsFullSwipe: true) {
                            Button("Remove", systemImage: "trash", role: .destructive) { remove(word.id) }
                        }
                }
                .swipeActionsContainer()
                .smoothChange(words)
            }
        }
    }

    private func addWord() {
        add(word)
        word = ""
    }
}
