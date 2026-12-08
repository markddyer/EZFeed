import Foundation

/// UK reference values for vitamins and minerals (daily), from Public Health England's "Government Dietary
/// Recommendations" (August 2016), Tables 3 to 6, which bring together DH 1991 and SACN's later reports. Open
/// Government Licence v3.0. Age 18 uses the 15-18 column; 19 and over use 19-64, 65-74 and 75+.
public enum ReferenceValues {
    public static let source =
        "Public Health England, Government Dietary Recommendations (2016), Tables 3-6. Open Government Licence v3.0."

    public static func daily(ageYears: Int, sex: Sex) -> [Nutrient: Double] {
        var values: [Nutrient: Double]
        switch (sex, ageYears) {
        case (.male, ..<19):
            values = [.vitaminAUg: 700, .thiaminMg: 1.0, .riboflavinMg: 1.3, .niacinMg: 16.5, .vitaminB6Mg: 1.5,
                      .ironMg: 11.3, .calciumMg: 1000, .zincMg: 9.5, .copperMg: 1.0, .seleniumUg: 70,
                      .phosphorusMg: 775]
        case (.female, ..<19):
            values = [.vitaminAUg: 600, .thiaminMg: 0.8, .riboflavinMg: 1.1, .niacinMg: 13.2, .vitaminB6Mg: 1.2,
                      .ironMg: 14.8, .calciumMg: 800, .zincMg: 7.0, .copperMg: 1.0, .seleniumUg: 60,
                      .phosphorusMg: 625]
        case (.male, ..<65):
            values = [.vitaminAUg: 700, .thiaminMg: 1.0, .riboflavinMg: 1.3, .niacinMg: 16.5, .vitaminB6Mg: 1.4,
                      .ironMg: 8.7]
        case (.female, ..<65):
            // Iron: 14.8 mg for women aged 19-50 (Table 6 note), then 8.7 mg.
            values = [.vitaminAUg: 600, .thiaminMg: 0.8, .riboflavinMg: 1.1, .niacinMg: 13.2, .vitaminB6Mg: 1.2,
                      .ironMg: ageYears < 50 ? 14.8 : 8.7]
        case (.male, ..<75):
            values = [.vitaminAUg: 700, .thiaminMg: 0.9, .riboflavinMg: 1.3, .niacinMg: 15.5, .vitaminB6Mg: 1.4,
                      .ironMg: 8.7]
        case (.female, ..<75):
            values = [.vitaminAUg: 600, .thiaminMg: 0.8, .riboflavinMg: 1.1, .niacinMg: 12.6, .vitaminB6Mg: 1.2,
                      .ironMg: 8.7]
        case (.male, _):
            values = [.vitaminAUg: 700, .thiaminMg: 0.9, .riboflavinMg: 1.3, .niacinMg: 15.1, .vitaminB6Mg: 1.4,
                      .ironMg: 8.7]
        case (.female, _):
            values = [.vitaminAUg: 600, .thiaminMg: 0.7, .riboflavinMg: 1.1, .niacinMg: 12.1, .vitaminB6Mg: 1.2,
                      .ironMg: 8.7]
        }
        // The same for every adult column.
        let shared: [Nutrient: Double] = [
            .vitaminB12Ug: 1.5, .folateUg: 200, .vitaminCMg: 40, .vitaminDUg: 10, .potassiumMg: 3500, .iodineUg: 140,
        ]
        values.merge(shared) { own, _ in own }
        if ageYears >= 19 {
            let adult: [Nutrient: Double] = switch sex {
            case .male: [.calciumMg: 700, .magnesiumMg: 300, .zincMg: 9.5, .copperMg: 1.2, .seleniumUg: 75,
                         .phosphorusMg: 550]
            case .female: [.calciumMg: 700, .magnesiumMg: 270, .zincMg: 7.0, .copperMg: 1.2, .seleniumUg: 60,
                           .phosphorusMg: 550]
            }
            values.merge(adult) { own, _ in own }
        } else {
            values[.magnesiumMg] = 300
        }
        return values
    }

    /// Fibre: 30 g a day from age 15 (SACN, Carbohydrates and Health, 2015; Tables 1 and 2).
    public static let fibreG: Double = 30
}
