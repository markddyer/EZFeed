import SwiftUI

/// DR-46 (owner, 14 December 2026: "a way to choose whether or not I use light or dark mode rather than have it
/// automatically happen"): the app's look, chosen in Me > Settings. `auto` follows the phone. The phone keeps the
/// choice (`@AppStorage`): it is not in the stored data and not in iCloud.
enum Appearance: String, CaseIterable, Identifiable {
    case auto, light, dark

    static let key = "appearance"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .auto: "Auto"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// nil: as the phone is set.
    var scheme: ColorScheme? {
        switch self {
        case .auto: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
