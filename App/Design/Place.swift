import SwiftUI

/// DR-31: each tab has its own strong colour, so one look says where you are. Every page and sheet opened from a tab
/// keeps that tab's colour (DESIGN.md, "Look and colour").
enum Place: String, CaseIterable, Sendable {
    case eat, today, plan, shopping, recipes, me

    var colours: PlaceColours {
        switch self {
        case .eat: .init(top: .init(light: 0x8CCBFA, dark: 0x2263A0), page: .init(light: 0xE3F1FD, dark: 0x143A66),
                         accent: .init(light: 0x1F6FC5, dark: 0xFFC94D))
        case .today: .init(top: .init(light: 0xBBA8FF, dark: 0x6440CF), page: .init(light: 0xEEE9FF, dark: 0x2B1B66),
                           accent: .init(light: 0x6B4DE6, dark: 0xFFC94D))
        case .plan: .init(top: .init(light: 0x7ADCE0, dark: 0x096971), page: .init(light: 0xDDF4F4, dark: 0x0A3E4A),
                          accent: .init(light: 0x0B7F86, dark: 0xFFC94D))
        case .shopping: .init(top: .init(light: 0x8FE0A8, dark: 0x196E3A), page: .init(light: 0xE0F5E6, dark: 0x10432A),
                              accent: .init(light: 0x1E8A4C, dark: 0xFFC94D))
        case .recipes: .init(top: .init(light: 0xFF9FCA, dark: 0xB42364), page: .init(light: 0xFFE6F0, dark: 0x571241),
                             accent: .init(light: 0xC2347E, dark: 0xFFC94D))
        case .me: .init(top: .init(light: 0xB5C3E4, dark: 0x4B5B81), page: .init(light: 0xE9EDF6, dark: 0x222C45),
                        accent: .init(light: 0x4C5E86, dark: 0xFFC94D))
        }
    }
}

/// The colours of one place.
struct PlaceColours: Equatable {
    /// The strong colour at the top of the page, and the deeper one it turns into.
    var top: Color
    var page: Color
    /// The chosen tab's picture.
    var accent: Color
    /// How much of the morning light shows, 0 to 1 (Eat only).
    var sun = 0.0

    /// The light on Eat: from 04:00, fading out from 16:00 to 17:00; the evening is plain blue.
    static func sunlight(at date: Date, calendar: Calendar) -> Double {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hours = Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
        return switch hours {
        case 4..<16: 1
        case 16..<17: 17 - hours
        default: 0
        }
    }
}

extension Color {
    /// A colour with a light and a dark value, from the hex numbers in DESIGN.md.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { UIColor(hex: $0.userInterfaceStyle == .dark ? dark : light) })
    }

    init(hex: UInt32) { self.init(uiColor: UIColor(hex: hex)) }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension EnvironmentValues {
    /// The colours of this tab, set once by `place`.
    @Entry var place: PlaceColours = Place.eat.colours
    /// A soft shade behind words on the page: Eat's yellow light is behind them in dark mode.
    @Entry var wordShade: Color = .clear
}

/// Boxes, quiet words and the page, in the colours of this place.
struct PlaceInk: ShapeStyle {
    enum Part { case quiet, box, page, plain(Color) }
    let part: Part

    func resolve(in environment: EnvironmentValues) -> Color {
        switch part {
        case .quiet: Palette.secondary
        case .box: Palette.surface
        case .page: environment.place.page
        case .plain(let colour): colour
        }
    }
}

extension ShapeStyle where Self == PlaceInk {
    static var quiet: PlaceInk { PlaceInk(part: .quiet) }
    static var box: PlaceInk { PlaceInk(part: .box) }
    static var page: PlaceInk { PlaceInk(part: .page) }
    static func quiet(when quiet: Bool, else colour: Color) -> PlaceInk { PlaceInk(part: quiet ? .quiet : .plain(colour)) }
    static func box(when box: Bool, else colour: Color) -> PlaceInk { PlaceInk(part: box ? .box : .plain(colour)) }
}

/// The page behind every screen (DR-31): the place's colour, bright at the top and deep lower down, edge to edge (D12).
/// On Eat also the soft yellow light from above.
struct PlaceBackground: View {
    @Environment(\.place) private var place
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        LinearGradient(stops: scheme == .dark
            ? [.init(color: place.top, location: 0), .init(color: place.page, location: 0.52)]
            : [.init(color: place.top, location: 0.12), .init(color: place.page, location: 0.46)],
            startPoint: .top, endPoint: .bottom)
            // Light mode keeps its blue: there the light is a hint only.
            .overlay(alignment: .top) { if place.sun > 0 { EatLight().opacity(place.sun * (scheme == .dark ? 1 : 0.6)) } }
            .allowsHitTesting(false)
    }
}

/// Morning light, not a sun (owner, 11 December 2026: "the center of the glow off the screen and just have the diffuse
/// areas on it", "much wider", "not just a small strip of yellow at the top"): it fills the width of the page and fades
/// out behind the first box. It fades through a bright rose, as a sunrise does: yellow straight into blue turns green,
/// and through a dull rose it turns brown. It drifts slowly (DR-17); with Reduce Motion on it stays still.
private struct EatLight: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let radius: CGFloat = 300
    /// A bell curve in many small steps.
    private static let stops: [Gradient.Stop] = (0...32).map { step in
        let part = Double(step) / 32
        let fade = exp(-pow(part * 3, 2) / 2) * (1 - pow(part, 4))
        let rose = min(1, pow(part * 1.55, 1.5))
        return .init(color: Palette.glowSun.mix(with: Palette.glowRose, by: rose).opacity(0.9 * fade), location: part)
    }

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
                let time = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
                RadialGradient(stops: Self.stops, center: .center, startRadius: 0, endRadius: Self.radius)
                    .frame(width: Self.radius * 2, height: Self.radius * 2)
                    .scaleEffect(x: proxy.size.width / 130, y: 1.85)
                    .position(x: proxy.size.width * (0.5 + 0.05 * sin(time / 9)), y: -140 + 6 * cos(time / 11))
            }
        }
        .clipped()
    }
}

extension View {
    /// A tab's colours, for it and everything opened from it.
    func place(_ place: Place) -> some View { modifier(InPlace(place: place)) }

    /// A screen's page.
    func placePage() -> some View { background { PlaceBackground().ignoresSafeArea() } }

    /// A sheet: one plain colour. The light comes from above the screen, not from a sheet's middle.
    func halfSheet() -> some View { modifier(HalfSheet()) }

    /// A row of a system list, in the colour of boxes.
    func boxRow() -> some View { environment(\.wordShade, .clear).listRowBackground(Palette.surface) }

    /// Words on the page: the soft shade behind them, where the yellow light is. In a box there is none.
    func onPage() -> some View { modifier(OnPage()) }

    /// Words to tap that stand on the page: a small plate behind them, so they can be read on any colour. It takes no
    /// room.
    func colouredOnPage() -> some View {
        background { RoundedRectangle(cornerRadius: 10).fill(Palette.pill).padding(.horizontal, -8).padding(.vertical, -4) }
    }

    /// Buttons pinned under a page that scrolls: the rows fade into the page's colour above them.
    func pinnedBottom() -> some View { modifier(PinnedBottom()) }
}

private struct InPlace: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    let place: Place
    /// The app can stay open while the light fades.
    @State private var minute = 0

    func body(content: Content) -> some View {
        let _ = minute
        var colours = place.colours
        colours.sun = place == .eat ? PlaceColours.sunlight(at: model.now, calendar: model.calendar) : 0
        return content
            .environment(\.place, colours)
            .environment(\.wordShade, colours.page.opacity(scheme == .dark ? colours.sun : 0))
            .task {
                while place == .eat, !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    minute += 1
                }
            }
    }
}

private struct HalfSheet: ViewModifier {
    @Environment(\.place) private var place

    func body(content: Content) -> some View {
        var plain = place
        plain.top = plain.page
        plain.sun = 0
        return content.environment(\.place, plain).environment(\.wordShade, .clear).presentationBackground(plain.page)
    }
}

private struct OnPage: ViewModifier {
    @Environment(\.wordShade) private var wordShade

    func body(content: Content) -> some View {
        content.shadow(color: wordShade, radius: 8).shadow(color: wordShade, radius: 3)
    }
}

private struct PinnedBottom: ViewModifier {
    @Environment(\.place) private var place

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background {
                LinearGradient(stops: [.init(color: place.page.opacity(0), location: 0),
                                       .init(color: place.page, location: 0.2)], startPoint: .top, endPoint: .bottom)
                    .padding(.top, -12)
                    .ignoresSafeArea(edges: .bottom)
            }
    }
}
