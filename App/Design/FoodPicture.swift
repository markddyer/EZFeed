import EZFeedRules
import ImageIO
import SwiftUI

/// A food's picture (DR-31): an emoji on a soft tint, picked from the food's name, else from its group in the UK food
/// table. It only helps the eye: the name always stands beside it.
struct FoodPicture: Equatable {
    enum Tint: CaseIterable {
        case veg, grain, dairy, meat, fruit, fish, nut, pot, drink

        var colour: Color { Color(hex: hexes.soft) }
        /// The big picture of a new recipe.
        var gradient: LinearGradient {
            LinearGradient(colors: [Color(hex: hexes.from), Color(hex: hexes.to)], startPoint: .topLeading,
                           endPoint: .bottomTrailing)
        }

        private var hexes: (soft: UInt32, from: UInt32, to: UInt32) {
            switch self {
            case .veg: (0xBFE8B5, 0xA8E063, 0x3FA65A)
            case .grain: (0xFFDF9E, 0xFFD65C, 0xF7A531)
            case .dairy: (0xBFE0FF, 0x9AD4FF, 0x4C8FE8)
            case .meat: (0xFFC4B5, 0xFFB347, 0xFF7A59)
            case .fruit: (0xFFC2D4, 0xFFA6C1, 0xF0568A)
            case .fish: (0xB3ECEC, 0x8FE9E4, 0x2BA3B8)
            case .nut: (0xE9CFAE, 0xEFC88B, 0xB97C43)
            case .pot: (0xFFD0A0, 0xFFC37A, 0xF27B3D)
            case .drink: (0xD9CCFF, 0xC3B1FF, 0x7F5AF0)
            }
        }
    }

    let emoji: String
    let tint: Tint

    static let other = FoodPicture(emoji: "🍽️", tint: .grain)

    /// DR-43: the name of this kind of food's picture on a plate ("plate-soup"), for Eat's card. Nil: no such kind.
    /// The picture itself may not be there yet: `PlatePictures.image`.
    var plate: String? {
        if emoji == "🥣" { return tint == .dairy ? "plate-yogurt" : "plate-porridge" }
        return Self.plates.first { $0.emojis.contains(emoji) }.map { "plate-" + $0.name }
    }

    /// About twenty kinds: a plate for each kind of meal, not for each food.
    static let plates: [(name: String, emojis: [String])] = [
        ("soup", ["🍲"]), ("sandwich", ["🥪", "🥯"]), ("pizza", ["🍕"]), ("pasta", ["🍝"]), ("noodles", ["🍜"]),
        ("curry", ["🍛"]), ("stew", ["🥘", "🌶️"]), ("salad", ["🥗", "🥬", "🥒", "🍅", "🥑"]), ("pie", ["🥧"]),
        ("eggs", ["🍳", "🥚"]), ("beans", ["🫘"]), ("rice", ["🍚"]), ("toast", ["🍞", "🥖"]), ("oatcakes", ["🫓"]),
        ("fish", ["🐟"]), ("chicken", ["🍗"]), ("meat", ["🥩", "🍖"]), ("potato", ["🥔"]),
        ("fruit", ["🍎", "🍐", "🍌", "🍊", "🍓", "🫐", "🍇", "🍑", "🍒"]), ("vegetables", ["🥦", "🥕", "🫛"]),
    ]

    /// The main food's words come first in the UK food table ("Yogurt, low fat, toffee"), so the words before the first
    /// comma are tried before the whole name.
    static func of(_ name: String, group: String = "") -> FoodPicture {
        let head = name.split(separator: ",", maxSplits: 1).first.map(String.init) ?? name
        return byWords(head) ?? byWords(name) ?? byGroup(group) ?? other
    }

    private static func byWords(_ name: String) -> FoodPicture? {
        let words = " " + plain(name) + " "
        for rule in rules where rule.words.contains(where: { words.contains(" \($0) ") }) {
            return FoodPicture(emoji: rule.emoji, tint: rule.tint)
        }
        return nil
    }

    /// Small letters, single spaces, and each word in its short form ("Potatoes" -> "potato").
    static func plain(_ name: String) -> String {
        name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_GB"))
            .lowercased().split { !$0.isLetter }.map { one(String($0)) }.joined(separator: " ")
    }

    private static func one(_ word: String) -> String {
        guard word.count > 3, word.hasSuffix("s"), !word.hasSuffix("ss"), !word.hasSuffix("us") else { return word }
        if word.hasSuffix("ies") { return word.count > 4 ? word.dropLast(3) + "y" : String(word.dropLast()) }
        if ["oes", "ches", "shes"].contains(where: word.hasSuffix) { return String(word.dropLast(2)) }
        return String(word.dropLast())
    }

    private struct Rule { let emoji: String, tint: Tint, words: [String] }

    private static func rule(_ emoji: String, _ tint: Tint, _ words: String...) -> Rule {
        Rule(emoji: emoji, tint: tint, words: words)
    }

    /// The first rule that fits wins: whole dishes, then names of two words, then single foods.
    private static let rules: [Rule] = [
        rule("🍲", .pot, "soup", "broth", "chowder", "minestrone", "bouillabaisse", "hotpot"),
        rule("🥪", .grain, "sandwich", "toastie", "panini"),
        rule("🍕", .grain, "pizza"), rule("🍔", .meat, "burger", "hamburger", "cheeseburger"),
        rule("🌯", .grain, "wrap", "burrito", "fajita", "enchilada"), rule("🌮", .grain, "taco"),
        rule("🍝", .grain, "lasagne", "lasagna", "spaghetti", "macaroni", "bolognese", "carbonara", "pasta", "penne",
             "tagliatelle", "ravioli", "gnocchi"),
        rule("🍜", .grain, "noodle", "ramen", "pho"), rule("🍣", .fish, "sushi"),
        rule("🍛", .pot, "curry", "dahl", "dal", "dhal", "masala", "korma", "biryani", "balti", "bhuna", "madras"),
        rule("🌶️", .meat, "chilli", "chili", "jalapeno"),
        rule("🥘", .pot, "stew", "casserole", "tagine", "paella", "stir fry", "goulash", "ratatouille", "bourguignon"),
        rule("🥗", .veg, "salad", "coleslaw"),
        rule("🥧", .pot, "pie", "pasty", "quiche", "crumble", "tart", "flan"),
        rule("🍳", .grain, "omelette", "scrambled egg", "fried egg", "baked egg", "poached egg", "frittata",
             "shakshuka"),
        rule("🍨", .dairy, "ice cream", "sorbet", "sundae"), rule("🥜", .nut, "peanut butter", "nut butter"),
        rule("🫘", .pot, "baked bean", "butter bean", "kidney bean", "bean"), rule("🥥", .nut, "coconut"),
        rule("🍠", .veg, "sweet potato", "butternut squash", "squash", "pumpkin"),
        rule("🍟", .grain, "chip", "fry", "potato wedge"), rule("🍿", .grain, "popcorn", "crisp"),
        rule("🧃", .drink, "juice", "squash drink", "smoothie", "cordial", "barley water"),
        rule("🥫", .pot, "ketchup", "mayonnaise", "pesto", "passata", "chutney", "pickle", "gravy", "stock", "stock cube",
             "sauce", "relish", "mustard", "vinegar"),
        rule("🧆", .pot, "hummus", "houmou", "houmous", "falafel"),
        rule("🍫", .nut, "chocolate", "brownie"), rule("🍩", .grain, "doughnut", "donut"),
        rule("🍪", .grain, "biscuit", "cookie", "shortbread", "flapjack", "digestive", "cereal bar", "snack bar"),
        rule("🫓", .grain, "oatcake", "naan", "pitta", "pita", "chapati", "chapatti", "flatbread", "tortilla",
             "crispbread", "cracker", "poppadom"),
        rule("🍘", .grain, "rice cake"), rule("🧁", .grain, "muffin", "cupcake"),
        // Fish before cake ("fish cakes").
        rule("🦐", .fish, "prawn", "shrimp", "scampi"), rule("🦀", .fish, "crab"), rule("🦞", .fish, "lobster"),
        rule("🦑", .fish, "squid", "calamari"), rule("🦪", .fish, "mussel", "oyster", "scallop", "cockle"),
        rule("🐟", .fish, "fish", "salmon", "cod", "haddock", "tuna", "mackerel", "sardine", "trout", "plaice",
             "pilchard", "herring", "kipper", "anchovy", "sea bass", "pollock", "fishcake", "kedgeree"),
        rule("🍰", .grain, "cake", "sponge", "gateau", "cheesecake", "trifle"),
        rule("🥞", .grain, "pancake", "crepe"), rule("🧇", .grain, "waffle"), rule("🥐", .grain, "croissant", "pastry"),
        rule("🥯", .grain, "bagel"), rule("🥖", .grain, "roll", "baguette", "ciabatta", "bun", "bap", "bloomer"),
        rule("🍞", .grain, "bread", "toast", "loaf", "crumpet", "sourdough", "scone"),
        rule("🥣", .grain, "porridge", "oat", "muesli", "granola", "cereal", "bran flake", "weetabix", "cornflake",
             "corn flake"),
        rule("🍚", .grain, "rice", "risotto", "couscous", "quinoa", "bulgur", "barley"),
        rule("🍮", .dairy, "custard", "pudding", "mousse", "dessert", "jelly"),
        rule("🥣", .dairy, "yogurt", "yoghurt", "skyr", "fromage frai", "fromage frais", "kefir"),
        rule("🧀", .dairy, "cheese", "cheddar", "feta", "mozzarella", "parmesan", "brie", "halloumi", "stilton", "edam",
             "paneer", "ricotta"),
        rule("🥓", .meat, "bacon", "gammon"), rule("🌭", .meat, "sausage", "hot dog", "frankfurter", "chorizo", "salami"),
        rule("🍗", .meat, "chicken", "turkey", "duck", "goose"),
        rule("🥩", .meat, "beef", "steak", "mince", "lamb", "venison", "veal", "liver", "kidney"),
        rule("🍖", .meat, "pork", "ham", "rib"),
        rule("🥚", .dairy, "egg"), rule("🫛", .veg, "pea", "mangetout", "edamame", "tofu", "soya"),
        rule("🫘", .pot, "lentil", "chickpea", "pulse"),
        rule("🥕", .veg, "carrot", "parsnip", "swede", "turnip"), rule("🥦", .veg, "broccoli", "cauliflower"),
        rule("🥔", .grain, "potato"), rule("🍅", .veg, "tomato"), rule("🧅", .veg, "onion", "shallot", "leek"),
        rule("🧄", .veg, "garlic"), rule("🥒", .veg, "cucumber", "courgette", "gherkin"),
        rule("🥬", .veg, "lettuce", "spinach", "kale", "cabbage", "sprout", "chard", "celery", "asparagu", "asparagus",
             "pak choi", "rocket", "watercress", "greens", "beetroot"),
        rule("🍄", .veg, "mushroom"), rule("🍆", .veg, "aubergine"), rule("🌽", .veg, "sweetcorn", "corn"),
        rule("🥑", .veg, "avocado", "guacamole"), rule("🫒", .veg, "olive", "oil"),
        rule("🍎", .fruit, "apple"), rule("🍐", .fruit, "pear"), rule("🍌", .fruit, "banana", "plantain"),
        rule("🍊", .fruit, "orange", "satsuma", "clementine", "mandarin", "tangerine", "grapefruit"),
        rule("🍋", .fruit, "lemon", "lime"), rule("🍇", .fruit, "grape", "raisin", "sultana", "currant", "plum", "prune",
                                                  "date", "fig"),
        rule("🍓", .fruit, "strawberry", "jam"), rule("🍒", .fruit, "cherry"),
        rule("🫐", .fruit, "blueberry", "raspberry", "blackberry", "berry", "cranberry", "blackcurrant"),
        rule("🍑", .fruit, "peach", "nectarine", "apricot"), rule("🥭", .fruit, "mango", "papaya"),
        rule("🍍", .fruit, "pineapple"), rule("🥝", .fruit, "kiwi"), rule("🍉", .fruit, "watermelon"),
        rule("🍈", .fruit, "melon"), rule("🍓", .fruit, "fruit"),
        rule("🥜", .nut, "nut", "peanut", "almond", "cashew", "walnut", "pistachio", "hazelnut", "pecan", "seed",
             "macadamia"),
        rule("🌰", .nut, "chestnut"),
        rule("☕", .drink, "coffee", "tea", "cappuccino", "latte", "cocoa"),
        rule("🍷", .drink, "wine", "port", "sherry", "prosecco", "champagne"),
        rule("🍺", .drink, "beer", "lager", "ale", "cider", "stout"),
        rule("🥃", .drink, "spirit", "gin", "vodka", "whisky", "whiskey", "rum", "brandy", "liqueur"),
        rule("🥤", .drink, "cola", "lemonade", "soft drink", "drink", "tonic"), rule("💧", .drink, "water"),
        rule("🥛", .dairy, "milk", "cream", "creme fraiche"), rule("🧈", .dairy, "butter", "margarine", "spread", "ghee"),
        rule("🍯", .nut, "honey", "syrup", "sugar", "marmalade", "treacle"), rule("🍬", .fruit, "sweet", "toffee", "candy",
                                                                                "fudge"),
        rule("🫑", .veg, "pepper"), rule("🧂", .grain, "salt"), rule("🌾", .grain, "flour", "wheat"),
        rule("🌿", .veg, "herb", "basil", "parsley", "coriander", "mint", "thyme", "oregano", "rosemary", "spice", "cumin",
             "paprika", "turmeric", "ginger", "cinnamon"),
    ]

    /// The UK food table's groups: the longest match wins.
    private static let groups: [(prefix: String, emoji: String, tint: Tint)] = [
        ("AB", "🥪", .grain), ("AC", "🍚", .grain), ("AD", "🍝", .grain), ("AE", "🍕", .grain), ("AI", "🥣", .grain),
        ("AM", "🍪", .grain), ("AN", "🍰", .grain), ("AO", "🥐", .grain), ("AS", "🍮", .dairy), ("A", "🍞", .grain),
        ("BL", "🧀", .dairy), ("BN", "🥣", .dairy), ("BP", "🍨", .dairy), ("BR", "🍮", .dairy), ("B", "🥛", .dairy),
        ("C", "🥚", .dairy), ("DA", "🥔", .grain), ("DB", "🫘", .pot), ("DF", "🫛", .veg), ("DR", "🥘", .pot),
        ("D", "🥬", .veg), ("FC", "🧃", .drink), ("F", "🍓", .fruit), ("G", "🥜", .nut), ("H", "🌿", .veg),
        ("JK", "🦐", .fish), ("JM", "🦪", .fish), ("J", "🐟", .fish), ("MAA", "🥓", .meat), ("MBG", "🍔", .meat),
        ("MC", "🍗", .meat), ("MIG", "🍛", .pot), ("MI", "🌭", .meat), ("MR", "🥘", .pot), ("M", "🥩", .meat),
        ("OC", "🫒", .veg), ("O", "🧈", .dairy), ("PAC", "☕", .drink), ("PE", "🧃", .drink), ("P", "🥤", .drink),
        ("QA", "🍺", .drink), ("QC", "🍺", .drink), ("QK", "🥃", .drink), ("Q", "🍷", .drink), ("SN", "🍿", .grain),
        ("SEA", "🍫", .nut), ("S", "🍬", .fruit), ("WA", "🍲", .pot), ("W", "🥫", .pot),
    ]

    private static func byGroup(_ group: String) -> FoodPicture? {
        guard !group.isEmpty else { return nil }
        return groups.filter { group.hasPrefix($0.prefix) }.max { $0.prefix.count < $1.prefix.count }
            .map { FoodPicture(emoji: $0.emoji, tint: $0.tint) }
    }
}

/// A food's picture in a row (42 pt), in the plan (50), on Eat's card (92) or beside an aisle (32). A recipe that has its
/// own photo shows the photo.
struct FoodThumb: View {
    @Environment(AppModel.self) private var model
    let name: String
    var food: FoodRef?
    var group = ""
    var size: CGFloat = 42

    var body: some View {
        Group {
            if let photo {
                Image(uiImage: photo).resizable().scaledToFill()
            } else {
                let picture = FoodPicture.of(name, group: group)
                Text(verbatim: picture.emoji).font(.system(size: size * 0.6))
                    .frame(width: size, height: size)
                    .background(picture.tint.colour)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.3))
        // A picture, not words: VoiceOver reads the name beside it.
        .accessibilityHidden(true)
    }

    private var photo: UIImage? {
        guard case .recipe(let id) = food, let data = model.recipes.first(where: { $0.id == id })?.photo else { return nil }
        return PhotoTiles.image(id, data: data)
    }
}

/// Smaller copies of the photos, so a list never draws the full ones. `pixels`: the long edge.
@MainActor
enum PhotoTiles {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(_ id: some CustomStringConvertible, data: Data, pixels: Int = 400) -> UIImage? {
        let key = "\(id)-\(data.count)-\(pixels)" as NSString
        if let kept = cache.object(forKey: key) { return kept }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: pixels,
              ] as CFDictionary)
        else { return nil }
        let image = UIImage(cgImage: small)
        cache.setObject(image, forKey: key)
        return image
    }
}

/// One picture across the width of a card (owner, 11 December 2026: "just the one image stretched across the width of
/// the card"): the recipe's own photo from its page, else the food's picture on its tint.
struct WidePicture: View {
    let photo: UIImage?
    let name: String
    var group = ""
    var height: CGFloat = 150

    var body: some View {
        Group {
            let picture = FoodPicture.of(name, group: group)
            if let photo = photo ?? PlatePictures.image(picture.plate) {
                // The photo fills the frame and is cut to it; it never makes the card wider. DR-43: a food with no
                // photo of its own has its kind's picture on a plate; with no such picture, the emoji as before.
                Color.clear.overlay { Image(uiImage: photo).resizable().scaledToFill() }
            } else {
                Text(verbatim: picture.emoji).font(.system(size: height * 0.55))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(picture.tint.gradient)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipped()
        // A picture, not words: VoiceOver reads the name under it.
        .accessibilityHidden(true)
    }
}
