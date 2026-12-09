import Foundation

/// N9: a packet's figures. The label values come from the pack (Open Food Facts or a label photo). A label value the
/// pack does not give is taken from the linked CoFID food and marked "estimated"; with no link it stays unknown, never
/// zero. Vitamins and minerals come only from the linked CoFID food ("Vitamins from: [food]"). N16: omega-3 comes
/// from the pack when the pack gives it, otherwise from the linked CoFID food (not marked "estimated").
public enum PacketNutrients {
    public struct Merged: Sendable, Equatable {
        public var per100g: Nutrients
        /// Label values filled from the CoFID link.
        public var estimated: [Nutrient]
        /// N3: liver and oily fish from the packet's name or its link; a drink from the pack.
        public var kind: FoodKind
        /// E8: the link's CoFID group, for cautious stand-ins.
        public var group: String
    }

    public static func merge(name: String, label: Nutrients, isDrink: Bool, linked: CoFIDFood?) -> Merged {
        var values = label
        var estimated: [Nutrient] = []
        if let linked {
            for nutrient in Nutrient.allCases where values[nutrient] == nil {
                guard let value = linked.per100g[nutrient] else { continue }
                values[nutrient] = value
                if Nutrient.label.contains(nutrient) { estimated.append(nutrient) }
            }
        }
        // R3-3: an unlinked liver pâté packet must still count as liver, so its own name counts too.
        var kind = CoFIDFood.kind(name: name, group: "").subtracting(.drink)
        if let linked { kind.formUnion(linked.asFood.kind.subtracting(.drink)) }
        if isDrink { kind.insert(.drink) }
        return Merged(per100g: values, estimated: estimated, kind: kind, group: linked?.group ?? "")
    }
}
