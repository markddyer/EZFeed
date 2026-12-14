import EZFeedRules
import SwiftUI

/// First run (DR-11, Part 1): birth month and year, sex, height, weight, activity and goal, with Apple Health for
/// height and weight (CEO-6). The kitchen list and scanning follow in step 3 (Design T7).
struct ProfileSetupView: View {
    @Environment(AppModel.self) private var model
    @State private var birthYear: Int?
    @State private var birthMonth: Int?
    @State private var sex: Sex?
    @State private var heightCm: Double?
    @State private var weightKg: Double?
    @State private var activity = ActivityLevel.typical
    @State private var goal = Goal.eatBetter
    @State private var askedHealth = false

    private var thisYear: Int { model.calendar.component(.year, from: model.now) }

    private var height: Double? { model.health.heightCm ?? heightCm }
    private var weight: Double? { model.health.weightKg ?? weightKg }

    private var complete: Bool {
        guard let birthYear, birthMonth != nil, sex != nil, let height, let weight else { return false }
        return birthYear <= thisYear && HealthRanges.heightCm.contains(height) && HealthRanges.weightKg.contains(weight)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Birth month", selection: $birthMonth) {
                        Text("Choose").tag(Int?.none)
                        ForEach(1...12, id: \.self) { month in
                            Text(model.calendar.monthSymbols[month - 1]).tag(Int?.some(month))
                        }
                    }
                    Picker("Birth year", selection: $birthYear) {
                        Text("Choose").tag(Int?.none)
                        ForEach((thisYear - 100...thisYear).reversed(), id: \.self) { year in
                            Text(String(year)).tag(Int?.some(year))
                        }
                    }
                    Picker("Sex", selection: $sex) {
                        Text("Female").tag(Sex?.some(.female))
                        Text("Male").tag(Sex?.some(.male))
                    }
                    .pickerStyle(.segmented)
                }
                .boxRow()
                Section {
                    if HealthReader.isAvailable, !askedHealth {
                        Button("Use Apple Health", systemImage: "heart.fill") {
                            askedHealth = true
                            Task { await model.readHealth() }
                        }
                    }
                    measure("Height", value: $heightCm, unit: "cm", fromHealth: model.health.heightCm)
                    measure("Weight", value: $weightKg, unit: "kg", fromHealth: model.health.weightKg)
                }
                .boxRow()
                Section {
                    Picker("Activity", selection: $activity) {
                        ForEach(ActivityLevel.allCases, id: \.self) { Text(Words.activity($0)).tag($0) }
                    }
                    Picker("Goal", selection: $goal) {
                        ForEach(Goal.allCases, id: \.self) { Text(Words.goal($0)).tag($0) }
                    }
                }
                .boxRow()
            }
            .textRole(.body)
            .tint(Palette.action)
            .scrollContentBackground(.hidden)
            .fadesAtFoot()  // DR-45: no band behind "Start"
            .dayPage()
            .navigationTitle("About you")
            .safeAreaInset(edge: .bottom) {
                Button("Start", action: save)
                    .buttonStyle(FilledButtonStyle())
                    .disabled(!complete)
                    .pinnedBand()  // DR-42: the corner's food lies above it
                    .padding(16)
            }
        }
    }

    private func measure(_ label: String, value: Binding<Double?>, unit: String, fromHealth: Double?) -> some View {
        HStack {
            Text(label)
            Spacer()
            if let fromHealth {
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(Words.number(fromHealth, digits: unit == "kg" ? 1 : 0)) \(unit)")
                    Text("from Apple Health").textRole(.small).foregroundStyle(.quiet)
                }
            } else {
                TextField(unit, value: value, format: .number.precision(.fractionLength(0...1)))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .fixedSize()
                Text(unit).foregroundStyle(.quiet)
            }
        }
    }

    private func save() {
        guard complete, let birthYear, let birthMonth, let sex else { return }
        model.editProfile { profile in
            profile.birthYear = birthYear
            profile.birthMonth = birthMonth
            profile.sex = sex.rawValue
            if let heightCm { profile.typedHeightCm = heightCm }
            if let weightKg {
                profile.typedWeightKg = weightKg
                profile.typedWeightAt = model.now
            }
            profile.activity = activity.rawValue
            profile.goal = goal.rawValue
        }
    }
}
