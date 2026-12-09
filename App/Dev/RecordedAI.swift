#if EZFEED_DEV
import EZFeedAI
import Foundation

/// EZFeedDev's `-aiRecorded` flag: recorded answers in the model's shape instead of Claude, for tap-through tests and
/// screenshots (Design T7's check). No request leaves the phone and nothing is billed. Made-up foods only.
enum RecordedAI {
    static var isOn: Bool { ProcessInfo.processInfo.arguments.contains("-aiRecorded") }

    /// The kitchen list a test types; the answer below splits it into 14 foods (DR-11: "14 foods found").
    static let kitchenWords = "Greek yoghurt, apples, cheddar, oatcakes, tuna tins, frozen peas, bananas, eggs, "
        + "wholemeal bread, milk, porridge oats, baked beans, carrots, hummus"

    /// Stands in for the AI's judgement: the choice sharing the most words with the item, then the one with the fewest
    /// extra words, then the first.
    static func closest(_ name: String, _ choices: [AIChoice]) -> AIChoice? {
        func words(_ text: String) -> [Substring] { text.lowercased().split { !$0.isLetter } }
        let wanted = Set(words(name))
        func score(_ choice: AIChoice) -> Int {
            let have = words(choice.name)
            return have.filter(wanted.contains).count * 100 - have.count
        }
        return choices.max { score($0) < score($1) }
    }

    static let kitchenItems: [TypedItemsAnswer.Item] = [
        .init(words: "Greek yoghurt", name: "yogurt greek style plain", grams: 150),
        .init(words: "apples", name: "apples eating raw", grams: 120),
        .init(words: "cheddar", name: "cheese cheddar english", grams: 30),
        .init(words: "oatcakes", name: "oatcakes plain retail", grams: 30),
        .init(words: "tuna tins", name: "tuna canned in brine", grams: 100),
        .init(words: "frozen peas", name: "peas frozen boiled", grams: 80),
        .init(words: "bananas", name: "bananas", grams: 100),
        .init(words: "eggs", name: "eggs chicken whole boiled", grams: 60),
        .init(words: "wholemeal bread", name: "bread wholemeal average", grams: 80),
        .init(words: "milk", name: "milk semi skimmed pasteurised", grams: 200),
        .init(words: "porridge oats", name: "porridge oats", grams: 40),
        .init(words: "baked beans", name: "baked beans in tomato sauce", grams: 200),
        .init(words: "carrots", name: "carrots old raw", grams: 80),
        .init(words: "hummus", name: "houmous", grams: 50),
    ]

    static let oatBar = LabelAnswer(
        name: "Made-up Oat Bar", foodType: "oat bar", energyKcal: .init(shown: true, amount: 441),
        fat: .init(shown: true, amount: 18), saturates: .init(shown: true, amount: 3.2),
        carbohydrate: .init(shown: true, amount: 58), sugars: .init(shown: true, amount: 21),
        fibre: .init(shown: true, amount: 6.5), protein: .init(shown: true, amount: 9.1),
        salt: .init(shown: true, amount: 0.45), portionGrams: .init(shown: true, amount: 40),
        packGrams: .init(shown: false), ingredients: "Oats (55%), honey, sunflower oil.", isDrink: false
    )
}

/// Answers each request from the recordings above: the first choice for each pick, the oat bar for any label.
struct RecordedTransport: AITransport {
    func send(_ request: AISend) async throws -> AIExchange {
        let reply: AIReply = switch request {
        case .typedWords: .typedItems(TypedItemsAnswer(items: RecordedAI.kitchenItems))
        case .foodPick(let pick):
            .foodPick(FoodPickAnswer(picks: pick.items.enumerated().map { index, item in
                .init(item: index, choiceID: RecordedAI.closest(item.name, item.choices)?.id ?? "none")
            }))
        case .label: .label(RecordedAI.oatBar)
        case .packetMatch(let match): .packetMatch(PacketMatchAnswer(choiceID: match.choices.first?.id ?? "none"))
        }
        return AIExchange(reply: reply, tokensIn: 0, tokensOut: 0, model: "recorded")
    }
}
#endif
