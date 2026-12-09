#if EZFEED_DEV
import ClaudeForFoundationModels
import Foundation
import FoundationModels
import UIKit

/// Spike 0c (OQ2): does a photo reach Claude through `ClaudeForFoundationModels` with App Attest,
/// and come back as checked numbers? EZFeedDev only, and only with the launch flag `-aiSpike photo`.
///
/// It draws a made-up UK packet label (no real product, no personal data), sends it as one request
/// (N10) to the label-photo model (N11), and prints one `spike-0c:` line with PASS or FAIL. Nothing
/// is saved (E19). On a phone it uses App Attest; in the simulator it uses the development key.
///
///     xcrun devicectl device process launch --device <id> --terminate-existing --console \
///       com.tracker.ezfeed.dev -aiSpike photo
enum PhotoSpike {
    static func runIfAsked(arguments: [String] = ProcessInfo.processInfo.arguments) {
        guard let flag = arguments.firstIndex(of: "-aiSpike"),
              arguments.indices.contains(flag + 1), arguments[flag + 1] == "photo" else { return }
        Task.detached(priority: .userInitiated) {
            SampleLaunch.say(await run())
        }
    }

    /// The figures printed on the made-up label, per 100 g. The label also has a per-bar column,
    /// so a reading that takes the wrong column fails.
    static let expected = LabelReading(
        name: "Made-up Oat Bar",
        kcalPer100g: 441, fatPer100g: 18.0, saturatesPer100g: 3.2, carbohydratePer100g: 58.0,
        sugarsPer100g: 21.0, fibrePer100g: 6.5, proteinPer100g: 9.1, saltPer100g: 0.45
    )

    static func run() async -> String {
        guard let auth = credential() else {
            return "spike-0c: FAIL (AI_ATTEST) no client ID or development key. fix: Config/Local.xcconfig"
        }
        guard let photo = madeUpLabel() else {
            return "spike-0c: FAIL could not draw the made-up label"
        }
        let model = ClaudeLanguageModel(name: AIModels.careful, auth: auth)
        let session = LanguageModelSession(
            model: model,
            instructions: "You read UK food packet labels from a photo. Report only what is printed. Use the per 100 g column."
        )
        let clock = ContinuousClock()
        let start = clock.now
        do {
            let response = try await session.respond(generating: LabelReading.self) {
                "Read this packet label: the product name and the per 100 g nutrition figures."
                Attachment(photo)
            }
            let seconds = (clock.now - start).components
            let time = String(format: "%.1f", Double(seconds.seconds) + Double(seconds.attoseconds) / 1e18)
            let wrong = differences(response.content)
            return wrong.isEmpty
                ? "spike-0c: PASS in \(time) s: name and 8 of 8 numbers right"
                : "spike-0c: FAIL in \(time) s: wrong \(wrong.joined(separator: ", "))"
        } catch {
            return "spike-0c: FAIL \(String(describing: error))"
        }
    }

    static func differences(_ reading: LabelReading) -> [String] {
        var wrong: [String] = []
        if !reading.name.localizedCaseInsensitiveContains("Oat Bar") { wrong.append("name \"\(reading.name)\"") }
        let pairs: [(String, Double, Double)] = [
            ("kcal", reading.kcalPer100g, expected.kcalPer100g),
            ("fat", reading.fatPer100g, expected.fatPer100g),
            ("saturates", reading.saturatesPer100g, expected.saturatesPer100g),
            ("carbohydrate", reading.carbohydratePer100g, expected.carbohydratePer100g),
            ("sugars", reading.sugarsPer100g, expected.sugarsPer100g),
            ("fibre", reading.fibrePer100g, expected.fibrePer100g),
            ("protein", reading.proteinPer100g, expected.proteinPer100g),
            ("salt", reading.saltPer100g, expected.saltPer100g),
        ]
        for (name, got, want) in pairs where abs(got - want) > 0.01 {
            wrong.append("\(name) \(got) (label \(want))")
        }
        return wrong
    }

    private static func credential() -> AuthMode? {
        #if targetEnvironment(simulator)
        guard let key = Bundle.main.object(forInfoDictionaryKey: "ClaudeDevAPIKey") as? String,
              key.hasPrefix("sk-ant-") else { return nil }
        return .apiKey(key)
        #else
        guard let clientID = Bundle.main.object(forInfoDictionaryKey: "ClaudeClientID") as? String,
              clientID.hasPrefix("clid_") else { return nil }
        return .appAttest(clientID: clientID)
        #endif
    }

    /// A plain black-on-white label, 900 by 1,000 pixels, like a photo taken straight on.
    static func madeUpLabel() -> CGImage? {
        let size = CGSize(width: 900, height: 1000)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let title: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 54), .foregroundColor: UIColor.black]
            let head: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 34), .foregroundColor: UIColor.black]
            let body: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 34), .foregroundColor: UIColor.black]
            ("Made-up Oat Bar" as NSString).draw(at: CGPoint(x: 50, y: 40), withAttributes: title)
            ("NUTRITION" as NSString).draw(at: CGPoint(x: 50, y: 150), withAttributes: head)
            ("Typical values" as NSString).draw(at: CGPoint(x: 50, y: 220), withAttributes: head)
            ("Per 100 g" as NSString).draw(at: CGPoint(x: 470, y: 220), withAttributes: head)
            ("Per 40 g bar" as NSString).draw(at: CGPoint(x: 660, y: 220), withAttributes: head)
            let rows: [(String, String, String)] = [
                ("Energy", "1850 kJ", "740 kJ"),
                ("", "441 kcal", "176 kcal"),
                ("Fat", "18.0 g", "7.2 g"),
                ("of which saturates", "3.2 g", "1.3 g"),
                ("Carbohydrate", "58.0 g", "23.2 g"),
                ("of which sugars", "21.0 g", "8.4 g"),
                ("Fibre", "6.5 g", "2.6 g"),
                ("Protein", "9.1 g", "3.6 g"),
                ("Salt", "0.45 g", "0.18 g"),
            ]
            for (index, row) in rows.enumerated() {
                let y = 290 + CGFloat(index) * 72
                UIColor.black.setFill()
                context.fill(CGRect(x: 50, y: y - 10, width: 800, height: 2))
                (row.0 as NSString).draw(at: CGPoint(x: 50, y: y), withAttributes: body)
                (row.1 as NSString).draw(at: CGPoint(x: 470, y: y), withAttributes: body)
                (row.2 as NSString).draw(at: CGPoint(x: 660, y: y), withAttributes: body)
            }
        }
        return image.cgImage
    }
}

/// What spike 0c asks Claude for: the label's name and its per 100 g figures.
@Generable
struct LabelReading: Equatable {
    @Guide(description: "The product name as printed on the label")
    var name: String
    @Guide(description: "Energy in kcal per 100 g")
    var kcalPer100g: Double
    @Guide(description: "Fat in grams per 100 g")
    var fatPer100g: Double
    @Guide(description: "Saturated fat in grams per 100 g")
    var saturatesPer100g: Double
    @Guide(description: "Carbohydrate in grams per 100 g")
    var carbohydratePer100g: Double
    @Guide(description: "Sugars in grams per 100 g")
    var sugarsPer100g: Double
    @Guide(description: "Fibre in grams per 100 g")
    var fibrePer100g: Double
    @Guide(description: "Protein in grams per 100 g")
    var proteinPer100g: Double
    @Guide(description: "Salt in grams per 100 g")
    var saltPer100g: Double
}
#endif
