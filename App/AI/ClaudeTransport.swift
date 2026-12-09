import ClaudeForFoundationModels
import EZFeedAI
import Foundation
import FoundationModels
import ImageIO

/// The real transport: Anthropic's package through Foundation Models. On a phone it uses App Attest with the client
/// ID (E53); in the simulator it uses the development key (`AI_NO_DEV_KEY` when there is none). The answer shapes
/// below are copied straight into `EZFeedAI`'s raw types, whose checks decide what the app may use (E47).
struct ClaudeTransport: AITransport {
    let auth: AuthMode?

    /// The credential this build carries, or nil (the gateway then reports `AI_NO_DEV_KEY` or `AI_ATTEST`).
    static func current() -> ClaudeTransport {
        #if targetEnvironment(simulator)
        let key = Bundle.main.object(forInfoDictionaryKey: "ClaudeDevAPIKey") as? String ?? ""
        return ClaudeTransport(auth: key.hasPrefix("sk-ant-") ? .apiKey(key) : nil)
        #else
        let clientID = Bundle.main.object(forInfoDictionaryKey: "ClaudeClientID") as? String ?? ""
        return ClaudeTransport(auth: clientID.hasPrefix("clid_") ? .appAttest(clientID: clientID) : nil)
        #endif
    }

    func send(_ request: AISend) async throws -> AIExchange {
        guard let auth else {
            #if targetEnvironment(simulator)
            throw ClaudeError.missingCredential
            #else
            throw ClaudeError.attestationFailed
            #endif
        }
        let claude = AIModels.model(for: request.job.tier)
        let model = ClaudeLanguageModel(name: claude, auth: auth)
        switch request {
        case .label(let label, let photos):
            let session = LanguageModelSession(model: model, instructions: LabelPhotoRequest.instructions)
            let images = photos.compactMap(Self.cgImage)
            let response = try await session.respond(generating: LabelShape.self, options: Self.options(1_500)) {
                label.prompt
                for image in images { Attachment(image) }
            }
            return exchange(.label(response.content.raw), session, claude)
        case .typedWords(let words):
            let session = LanguageModelSession(model: model, instructions: TypedWordsRequest.instructions)
            let response = try await session.respond(to: words.prompt, generating: TypedItemsShape.self,
                                                     options: Self.options(2_000))
            return exchange(.typedItems(response.content.raw), session, claude)
        case .foodPick(let pick):
            let session = LanguageModelSession(model: model, instructions: FoodPickRequest.instructions)
            let response = try await session.respond(to: pick.prompt, generating: FoodPickShape.self,
                                                     options: Self.options(2_000))
            return exchange(.foodPick(response.content.raw), session, claude)
        case .packetMatch(let match):
            let session = LanguageModelSession(model: model, instructions: PacketMatchRequest.instructions)
            let response = try await session.respond(to: match.prompt, generating: PacketMatchShape.self,
                                                     options: Self.options(200))
            return exchange(.packetMatch(PacketMatchAnswer(choiceID: response.content.choiceID)), session, claude)
        }
    }

    private func exchange(_ reply: AIReply, _ session: LanguageModelSession, _ model: ClaudeModel) -> AIExchange {
        AIExchange(reply: reply, tokensIn: session.usage.input.totalTokenCount,
                   tokensOut: session.usage.output.totalTokenCount, model: model.id)
    }

    /// A limit on each answer, so a runaway answer is cut off (CEO-8 (1) then fails it) rather than billed.
    private static func options(_ tokens: Int) -> GenerationOptions {
        GenerationOptions(maximumResponseTokens: tokens)
    }

    private static func cgImage(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}

// MARK: - Answer shapes (guided generation). Each copies into its `EZFeedAI` raw type and nothing else reads it.

@Generable struct LabelFigureShape {
    @Guide(description: "true when the label prints this value")
    var shown: Bool
    @Guide(description: "The value; 0 when not shown")
    var amount: Double

    var raw: LabelFigure { LabelFigure(shown: shown, amount: amount) }
}

@Generable struct LabelShape {
    @Guide(description: "A short product name, at most 5 words")
    var name: String
    @Guide(description: "A short food type, for example oat bar or cheddar cheese")
    var foodType: String
    @Guide(description: "Energy in kcal per 100 g or 100 ml")
    var energyKcal: LabelFigureShape
    @Guide(description: "Fat in grams per 100 g or 100 ml")
    var fat: LabelFigureShape
    @Guide(description: "Saturates in grams per 100 g or 100 ml")
    var saturates: LabelFigureShape
    @Guide(description: "Carbohydrate in grams per 100 g or 100 ml")
    var carbohydrate: LabelFigureShape
    @Guide(description: "Sugars in grams per 100 g or 100 ml")
    var sugars: LabelFigureShape
    @Guide(description: "Fibre in grams per 100 g or 100 ml")
    var fibre: LabelFigureShape
    @Guide(description: "Protein in grams per 100 g or 100 ml")
    var protein: LabelFigureShape
    @Guide(description: "Salt in grams per 100 g or 100 ml")
    var salt: LabelFigureShape
    @Guide(description: "The stated portion in grams or ml, when printed")
    var portionGrams: LabelFigureShape
    @Guide(description: "The pack size in grams or ml, when printed")
    var packGrams: LabelFigureShape
    @Guide(description: "The ingredients list as printed, or empty")
    var ingredients: String
    @Guide(description: "true for a drink")
    var isDrink: Bool

    var raw: LabelAnswer {
        LabelAnswer(name: name, foodType: foodType, energyKcal: energyKcal.raw, fat: fat.raw, saturates: saturates.raw,
                    carbohydrate: carbohydrate.raw, sugars: sugars.raw, fibre: fibre.raw, protein: protein.raw,
                    salt: salt.raw, portionGrams: portionGrams.raw, packGrams: packGrams.raw, ingredients: ingredients,
                    isDrink: isDrink)
    }
}

@Generable struct TypedItemShape {
    @Guide(description: "The words this food came from")
    var words: String
    @Guide(description: "A plain food name to search a UK food table")
    var name: String
    @Guide(description: "The usual amount one adult eats at one time, in grams")
    var grams: Double
}

@Generable struct TypedItemsShape {
    var items: [TypedItemShape]

    var raw: TypedItemsAnswer {
        TypedItemsAnswer(items: items.map { .init(words: $0.words, name: $0.name, grams: $0.grams) })
    }
}

@Generable struct FoodPickShape {
    @Generable struct Pick {
        @Guide(description: "The item number")
        var item: Int
        @Guide(description: "A choice ID from that item's list, or none")
        var choiceID: String
    }

    var picks: [Pick]

    var raw: FoodPickAnswer {
        FoodPickAnswer(picks: picks.map { .init(item: $0.item, choiceID: $0.choiceID) })
    }
}

@Generable struct PacketMatchShape {
    @Guide(description: "A choice ID from the list, or none")
    var choiceID: String
}
