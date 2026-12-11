import EZFeedRules
import Foundation

/// Build step 6's screen words (DR-30): typed meals (DR-7, N12, E30) and "Ideas from my fridge" (DR-10, N12).
extension Words {
    /// A typed meal's name on one line: its first 5 words.
    static func mealName(_ words: String) -> String {
        let parts = words.split(whereSeparator: \.isWhitespace)
        return startUpper(parts.prefix(5).joined(separator: " ")) + (parts.count > 5 ? "…" : "")
    }

    static func startUpper(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    /// N12: "Waiting to read"; then "Check and log" once the AI read it. After 3 refused answers it stops by itself.
    static func mealState(_ meal: MealRecord, reading: Bool) -> String {
        if meal.isRead { return ScreenLines.checkAndLog }
        if reading { return ScreenLines.reading }
        return meal.tries >= AppModel.mealTries ? ScreenLines.cantReadWords : ScreenLines.waitingToRead
    }

    /// E30: on the card, while today's typed meals are not in the totals.
    static func mealsNotRead(_ count: Int, allRead: Bool) -> String {
        let meals = count == 1 ? "1 meal" : "\(count) meals"
        return meals + (allRead ? " to check." : " not read yet.")
    }

    static func tickOnList(_ count: Int) -> String { "Tick \(count) on your list" }

    static var mealLinesForTests: [String] {
        [mealsNotRead(1, allRead: false), mealsNotRead(2, allRead: true), tickOnList(3)]
    }
}

extension ScreenLines {
    static let whatDidYouEat = "What did you eat?"
    static let readMeal = "Read this meal"
    static let readLater = "Read later"
    static let waitingToRead = "Waiting to read"
    static let cantReadWords = "Can't read these words"
    static let checkAndLog = "Check and log"
    static let pickFoods = "Pick foods"
    static let addFood = "Add a food"
    static let fridgeIdeas = "Ideas from my fridge"
    /// The same, as a button in a row (mockup panel 7).
    static let fridge = "Fridge"
    static let cantReadPhoto = "Can't read the photo. Try later."
    static let retake = "Retake"
    static let eatNow = "Eat now"
    static let onYourList = "On your shopping list"
    static let ticked = "Ticked."

    static let mealLines = [whatDidYouEat, readMeal, readLater, waitingToRead, cantReadWords, checkAndLog, pickFoods, addFood,
                            fridgeIdeas, fridge, cantReadPhoto, retake, eatNow, onYourList, ticked]
}
