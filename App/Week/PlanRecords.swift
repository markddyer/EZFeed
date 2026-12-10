import EZFeedRules
import Foundation

/// Reads one item, or nil: an item from a newer build never stops the others from loading (E26).
private struct Lenient<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
}

private func decodeList<Value: Decodable>(_ data: Data) -> [Value] {
    guard !data.isEmpty else { return [] }
    return ((try? JSONDecoder().decode([Lenient<Value>].self, from: data)) ?? []).compactMap(\.value)
}

/// Who made a week's plan. Raw values are stored.
enum PlanMaker: String {
    /// E59: by itself, Sunday 18:00 or the first open after it.
    case sunday
    /// "Make this week's plan".
    case owner
}

extension PlanRecord {
    var monday: FoodDay? { FoodDay(string: weekStart) }

    /// False while the week holds only dishes the owner added ("Add to this week", "Cook today").
    var isMade: Bool { !madeBy.isEmpty }

    var rows: [PlanRow] {
        get { decodeList(rowsJSON) }
        set { rowsJSON = (try? JSONEncoder().encode(newValue)) ?? rowsJSON }
    }

    var notes: [PlanNote] {
        get { decodeList(notesJSON) }
        set { notesJSON = (try? JSONEncoder().encode(newValue)) ?? notesJSON }
    }
}

extension BatchRecord {
    convenience init(_ batch: Batch) {
        self.init()
        id = batch.id
        let ref = batch.recipe.stored
        refKind = ref.kind
        refValue = ref.value
        name = batch.name
        cookedAt = batch.cookedAt
        hasRice = batch.hasRice
        freezesWell = batch.freezesWell
        self.batch = batch
    }

    /// As stored: a portion with an `entryID` is eaten only while that log entry exists (`AppModel.stock`).
    var batch: Batch {
        get {
            Batch(id: id, recipe: FoodRef(kind: refKind, value: refValue), name: name, cookedAt: cookedAt,
                  hasRice: hasRice, freezesWell: freezesWell, portions: decodeList(portionsJSON))
        }
        set {
            cookedAt = newValue.cookedAt
            portionsJSON = (try? JSONEncoder().encode(newValue.portions)) ?? portionsJSON
        }
    }
}

/// One change the app made to the plan by itself, or after a swap: a line with Undo (DR-24, E54). Kept in memory.
struct PlanChange: Identifiable, Equatable {
    let id = UUID()
    /// nil: nothing to say (an eaten meal's rows went), but Undo of the log still puts them back.
    let text: String?
    /// The rows taken away or changed, as they were.
    let old: [PlanRow]
    let new: [PlanRow]
    /// The unplanned log entries that caused it: Undo of the log undoes the change too.
    var causes: Set<UUID> = []
    /// E54: swapped because of a limit. Undo puts the row back and the app leaves it.
    var byLimit = false
    /// A "never" word or a removed food cannot be put back.
    var canUndo = true
}

/// What the app holds about the plan while it runs. The stored part is in `PlanRecord` and `BatchRecord`.
struct PlanState {
    /// Every row of the loaded weeks (last week's, this week's, next week's).
    var rows: [PlanRow] = []
    /// Where each coming portion is from, and what to freeze or move (N6).
    var portions: PlanPortions?
    /// DR-10: "Planning...".
    var isPlanning = false
    var changes: [PlanChange] = []
    /// Goes up with every change, so a search that ran meanwhile knows its facts are old.
    var version = 0
    var waiting = Work()

    /// What to do once the current work is done.
    struct Work {
        /// DR-24: a goal change, or an unplanned log that was changed or deleted.
        var mustReplan = false
        var causes: Set<UUID> = []
        /// The owner's own swap today: one line and one Undo with what it changes.
        var old: [PlanRow] = []
        var new: [PlanRow] = []
        /// E54.
        var mustRecheck = false

        mutating func merge(_ other: Work) {
            mustReplan = mustReplan || other.mustReplan
            causes.formUnion(other.causes)
            old += other.old
            new += other.new
            mustRecheck = mustRecheck || other.mustRecheck
        }
    }
}
