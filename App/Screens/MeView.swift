import EZFeedRules
import SwiftUI

/// The Me tab (DR-5): logged days and the use check, the goal with its aim and range and the need it comes from,
/// "Your daily targets", "You", the eating window and meal times, then settings. AI use (DR-28) comes with step 3.
struct MeView: View {
    @Environment(AppModel.self) private var model
    @State private var weightSheet = false
    @State private var openSource: String?
    @State private var path = NavigationPath()
    @State private var opened = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: PageTitle.groupSpace) {
                    top
                    if let targets = model.targets { yourTargets(targets) }
                    you
                    eatingTimes
                    settings
                }
                .padding(.horizontal, 16)
                .padding(.top, PageTitle.topSpace)
                .padding(.bottom, 24)
            }
            .dayPage()
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { value in
                switch value {
                case "aiUse": AIUseView()
                case "hunt": HuntSettingsView()
                case "notKeen":
                    FoodWordsView(title: ScreenLines.notKeenOn, words: model.dislikeList.words, add: model.addDisliked,
                                  remove: model.removeDisliked)
                default:
                    FoodWordsView(title: ScreenLines.neverList, words: model.neverList.words, add: model.addNever,
                                  remove: model.removeNever)
                }
            }
        }
        .onAppear {
            // EZFeedDev: `-openScreen aiUse` opens straight on AI use.
            guard !opened else { return }
            opened = true
            if model.launch.screen == .aiUse { path.append("aiUse") }
        }
        .sheet(isPresented: $weightSheet) { WeightSheet() }
    }

    // MARK: Top

    @ViewBuilder private var top: some View {
        let days = model.loggedDays
        PageTitle(title: "Me", line: days.of > 0 ? "Logged days: \(days.count) of \(days.of)" : nil)
        if model.backupOff { WarningLine(text: ScreenLines.backupOff) }
        if let line = model.expiryLine { WarningLine(text: line) }
        VStack(alignment: .leading, spacing: 6) {
            if let line = UseCheck.line(model.medianLogSeconds) {
                Text(line).textRole(.detail).foregroundStyle(.quiet).onPage()
            }
            if let off = model.targetsOff {
                Text(Words.targetsOff(off)).textRole(.body).foregroundStyle(Palette.ink).onPage()
            }
            if let targets = model.targets {
                Text(Words.goal(targets.goal)).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                Text(Self.aim(targets)).textRole(.body).foregroundStyle(Palette.ink).onPage()
                Text(Self.need(targets.need)).textRole(.detail).foregroundStyle(.quiet).onPage()
                if let block = targets.switchedToEatBetter {
                    Text(Words.switchedToEatBetter(block)).textRole(.detail).foregroundStyle(Palette.cautionText)
                }
                if targets.goal == .loseWeight, targets.bmiAlreadyHealthy {
                    Text(ScreenLines.bmiHealthy).textRole(.detail).foregroundStyle(.quiet)
                }
            }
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

    // MARK: Your daily targets

    private func yourTargets(_ targets: DayTargets) -> some View {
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
        return VStack(alignment: .leading, spacing: 8) {
            // Owner, 9 Dec 2026 (A): "daily" answers "a day or a week?"; weekly rows say "a week".
            Text("Your daily targets").textRole(.sectionTitle).foregroundStyle(Palette.ink)
            VStack(spacing: 0) {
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
                    if index < rows.count - 1 { Divider() }
                }
            }
            .surface(padding: 14)
        }
    }

    // MARK: You

    private var you: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("You").textRole(.sectionTitle).foregroundStyle(Palette.ink)
            VStack(spacing: 0) {
                Button { weightSheet = true } label: {
                    row("Weight", value: model.ruleProfile.map { "\(Words.number($0.weightKg, digits: 1)) kg" } ?? "—",
                        note: model.weightFromHealth ? "from Apple Health" : nil)
                }
                .buttonStyle(.plain)
                Divider()
                row("Height", value: model.ruleProfile.map { "\(Words.number($0.heightCm)) cm" } ?? "—",
                    note: model.heightFromHealth ? "from Apple Health" : nil)
                Divider()
                row("Age", value: model.ageYears.map(String.init) ?? "—", note: nil)
                Divider()
                row("Sex", value: model.ruleProfile.map { $0.sex == .female ? "Female" : "Male" } ?? "—", note: nil)
                Divider()
                Picker("Activity", selection: profileBinding(\.activity)) {
                    ForEach(ActivityLevel.allCases, id: \.rawValue) { Text(Words.activity($0)).tag($0.rawValue) }
                }
                .frame(minHeight: 50)
                Divider()
                Picker("Goal", selection: profileBinding(\.goal)) {
                    ForEach(Goal.allCases, id: \.rawValue) { Text(Words.goal($0)).tag($0.rawValue) }
                }
                .frame(minHeight: 50)
                if model.ruleProfile?.sex == .female {
                    Divider()
                    Toggle("Pregnant", isOn: profileBinding(\.pregnant)).frame(minHeight: 50)
                    Divider()
                    Toggle("Breastfeeding", isOn: profileBinding(\.breastfeeding)).frame(minHeight: 50)
                }
            }
            .textRole(.body)
            .tint(Palette.action)
            .surface(padding: 14)
        }
    }

    private func row(_ name: String, value: String, note: String?) -> some View {
        HStack {
            Text(name).textRole(.body).foregroundStyle(Palette.ink)
            Spacer()
            VStack(alignment: .trailing, spacing: 0) {
                Text(value).textRole(.body).foregroundStyle(Palette.ink)
                if let note { Text(note).textRole(.small).foregroundStyle(.quiet) }
            }
        }
        .frame(minHeight: 50)
        .contentShape(.rect)
    }

    // MARK: Eating times

    private var eatingTimes: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Eating times").textRole(.sectionTitle).foregroundStyle(Palette.ink)
            VStack(spacing: 0) {
                time("First meal", \.firstMealMinute)
                Divider()
                time("Last meal", \.lastMealMinute)
                Divider()
                time("Breakfast ends", \.breakfastEnds)
                Divider()
                time("Lunch ends", \.lunchEnds)
                Divider()
                time("Evening meal ends", \.eveningMealEnds)
            }
            .surface(padding: 14)
        }
    }

    private func time(_ label: String, _ path: ReferenceWritableKeyPath<ProfileRecord, Int>) -> some View {
        DatePicker(label, selection: minutesBinding(path), displayedComponents: .hourAndMinute)
            .textRole(.body)
            .foregroundStyle(Palette.ink)
            .frame(minHeight: 50)
    }

    // MARK: Settings

    private func wordsRow(_ value: String, _ title: String, count: Int) -> some View {
        NavigationLink(value: value) {
            HStack {
                Text(title).foregroundStyle(Palette.ink)
                Spacer()
                Text("\(count)").foregroundStyle(.quiet)
                Image(systemName: "chevron.right").foregroundStyle(.quiet)
            }
            .frame(minHeight: 50)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Settings").textRole(.sectionTitle).foregroundStyle(Palette.ink)
            VStack(spacing: 0) {
                Toggle("Meal reminders", isOn: profileBinding(\.mealReminders))
                    .frame(minHeight: 50)
                Divider()
                wordsRow("never", ScreenLines.neverList, count: model.neverList.words.count)
                Divider()
                // Only the hunt uses this list, so a build without the hunt has no row.
                if model.hunt.deployment != nil {
                    wordsRow("notKeen", ScreenLines.notKeenOn, count: model.dislikeList.words.count)
                    Divider()
                }
                // N13 route 2: on once the owner has pasted the key. A build without the hunt's ID has no row.
                if model.hunt.deployment != nil {
                    NavigationLink(value: "hunt") {
                        HStack {
                            Text(ScreenLines.weeklyHunt).foregroundStyle(Palette.ink)
                            Spacer()
                            Text(model.huntOn ? "On" : "Off").foregroundStyle(.quiet)
                            Image(systemName: "chevron.right").foregroundStyle(.quiet)
                        }
                        .frame(minHeight: 50)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    Divider()
                }
                // DR-28: AI cost lives here, not on the Me page itself.
                NavigationLink(value: "aiUse") {
                    HStack {
                        Text(ScreenLines.aiUse).foregroundStyle(Palette.ink)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.quiet)
                    }
                    .frame(minHeight: 50)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            .textRole(.body)
            .tint(Palette.action)
            .surface(padding: 14)
        }
    }

    // MARK: Bindings

    private func profileBinding<Value>(_ path: ReferenceWritableKeyPath<ProfileRecord, Value>) -> Binding<Value>
        where Value: Equatable {
        Binding(
            get: { model.profile.map { $0[keyPath: path] } ?? ProfileRecord()[keyPath: path] },
            set: { value in model.editProfile { $0[keyPath: path] = value } })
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

/// The "never" list (D14): words that block a food everywhere it is suggested; logging still works. And "Not keen on"
/// (owner, 11 December 2026): words the weekly hunt leaves out as a main ingredient.
struct FoodWordsView: View {
    let title: String
    let words: [String]
    let add: (String) -> Void
    let remove: (String) -> Void
    @State private var word = ""

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("Food or ingredient", text: $word)
                        .submitLabel(.done)
                        .onSubmit(addWord)
                    Button("Add", action: addWord).disabled(word.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .boxRow()
            Section {
                ForEach(words, id: \.self) { word in
                    Text(word)
                        .swipeActions {
                            Button("Remove", role: .destructive) { remove(word) }
                        }
                }
            }
            .boxRow()
        }
        .textRole(.body)
        .scrollContentBackground(.hidden)
        .dayPage()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func addWord() {
        add(word)
        word = ""
    }
}
