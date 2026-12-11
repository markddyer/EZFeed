import EZFeedRules
import SwiftUI

// The shared parts from DESIGN.md ("Shared parts", "Depth", "Corners", DR-15, DR-17, DR-22).

extension View {
    /// A box or list surface (DR-15): white with a 1 pt edge and a soft shadow in light mode; #28241F with no
    /// shadow in dark mode. Corners 22 pt.
    func surface(padding: CGFloat = 16) -> some View {
        modifier(SurfaceModifier(padding: padding))
    }

    /// DR-17: the screen's movement, or a short fade when Reduce Motion is on.
    func smoothChange<Value: Equatable>(_ value: Value) -> some View {
        modifier(SmoothChange(value: value))
    }
}

private struct SurfaceModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dayColours) private var dayColours
    let padding: CGFloat

    func body(content: Content) -> some View {
        content
            .inBox(dayColours)
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.box, in: .rect(cornerRadius: 22))
            .overlay {
                if scheme == .light {
                    RoundedRectangle(cornerRadius: 22).strokeBorder(Palette.edge, lineWidth: 1)
                }
            }
            .shadow(color: scheme == .light ? Palette.ink.opacity(0.06) : .clear, radius: 4, y: 2)
    }
}

private struct SmoothChange<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let value: Value

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.35), value: value)
    }
}

/// Main buttons: `action` fill, `onAction` text, 14 pt corners (DR-20: "tap here" colour).
struct FilledButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textRole(.headline)
            .foregroundStyle(Palette.onAction)
            .padding(.vertical, 6)  // room at very large text; at the usual sizes 50 pt is still taller
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 12)
            .background(Palette.action.opacity(isEnabled ? 1 : 0.4), in: .rect(cornerRadius: 14))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

/// "Something else" and other second choices: outlined in `action`.
struct OutlinedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textRole(.headline)
            .foregroundStyle(Palette.action)
            .padding(.vertical, 6)  // room at very large text; at the usual sizes 50 pt is still taller
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 12)
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.action, lineWidth: 1.5))
            .contentShape(.rect(cornerRadius: 14))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

/// The small outlined capsule at the end of a list row ("Ate it").
struct CapsuleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textRole(.detail)
            .fontWeight(.semibold)
            .foregroundStyle(Palette.action)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .overlay(Capsule().strokeBorder(Palette.action, lineWidth: 1.5))
            .contentShape(.capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Side by side at normal sizes; stacked at the accessibility text sizes (DR-22).
struct AdaptiveStack<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var size
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 8, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if size.isAccessibilitySize {
            VStack(alignment: .leading, spacing: spacing, content: content)
        } else {
            HStack(spacing: spacing, content: content)
        }
    }
}

/// A button's icon and words; at accessibility sizes the words only, so "Type it" keeps to whole words.
struct RoomyLabelStyle: LabelStyle {
    @Environment(\.dynamicTypeSize) private var size

    func makeBody(configuration: Configuration) -> some View {
        if size.isAccessibilitySize { configuration.title } else { Label(configuration) }
    }
}

/// A day's short name over its date ("Wed", "Today"), one column wide; at accessibility sizes as wide as its words.
struct DayLabel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var size
    let day: FoodDay
    var chosen = false

    var body: some View {
        let isToday = day == model.today
        let start = day.start(calendar: model.calendar)
        VStack(alignment: .leading, spacing: 0) {
            Text(start.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "en_GB"))))
                .textRole(.headline)
                .foregroundStyle(isToday || chosen ? Palette.action : Palette.ink)
            Text(isToday ? "Today" : start.formatted(.dateTime.day()))
                .textRole(.small)
                .foregroundStyle(.quiet)
        }
        .frame(width: size.isAccessibilitySize ? nil : 52, alignment: .leading)
    }
}

/// Stands in for a food photo until recipes and packets bring their own (step 3 and 4): the first letter on a soft
/// tile. 36 pt in rows, 28 pt in Recent chips; corners 10 pt.
struct FoodThumb: View {
    let name: String
    var size: CGFloat = 36

    private static let tints: [Color] = [Palette.glowBlush, Palette.glowMidday, Palette.glowEvening]

    var body: some View {
        let letter = name.first.map { String($0).uppercased() } ?? "·"
        let tint = Self.tints[abs(name.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }) % Self.tints.count]
        Text(letter)
            .font(.system(size: size * 0.45, weight: .semibold, design: .rounded))
            .foregroundStyle(Palette.ink)
            .frame(width: size, height: size)
            .background(tint.opacity(0.7), in: .rect(cornerRadius: size > 30 ? 10 : 8))
            // A picture, not words: VoiceOver reads the name beside it.
            .accessibilityHidden(true)
    }
}

/// The page behind every screen, in the time-of-day colours (D11, DR-17, DR-19). In the morning every screen has the
/// same page (owner, 11 December 2026): in dark mode blue from top to bottom, with soft yellow light from above,
/// because a dark apricot is brown. At midday (sky) and in the evening (indigo) only Today has the glow. The glow
/// drifts slowly, and one time of day blends into the next over an hour, never with a jump. With Reduce Motion on it
/// stays still.
struct GlowBackground: View {
    /// Today: the glow shows at every time of day, not only in the morning.
    var allDay = false
    @Environment(\.dayColours) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            look.page
            if allDay || look.dawn > 0 { drifting.opacity(allDay ? 1 : look.dawn) }
            if look.sun > 0 { sun.opacity(look.sun) }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
    }

    private var drifting: some View {
        let colour = look.glow
        return TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            let drift = Float(sin(t / 9)) * 0.08
            let lift = Float(cos(t / 11)) * 0.05
            MeshGradient(
                width: 3, height: 3,
                points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.45 + lift], [0.5 + drift, 0.4 - lift], [1, 0.5 + lift],
                    [0, 1], [0.5, 1], [1, 1],
                ],
                colors: [
                    colour, colour.opacity(0.85), colour,
                    colour.opacity(0.55), colour.opacity(0.45), colour.opacity(0.5),
                    .clear, .clear, .clear,
                ])
        }
        .frame(height: 320)
    }

    /// Morning light, not a sun (owner, 11 December 2026: "the center of the glow off the screen and just have the
    /// diffuse areas on it", "much wider", "not just a small strip of yellow at the top"): it fills the width of the
    /// page and fades out behind the first box. It fades through a bright rose, as a sunrise does: yellow straight
    /// into blue turns green, and through a dull rose it turns brown.
    private var sun: some View {
        GeometryReader { proxy in
            RadialGradient(stops: Self.sunStops, center: .center, startRadius: 0, endRadius: Self.sunRadius)
                .frame(width: Self.sunRadius * 2, height: Self.sunRadius * 2)
                .scaleEffect(x: proxy.size.width / 130, y: 1.85)
                .position(x: proxy.size.width * 0.5, y: -140)
        }
        .clipped()
    }

    private static let sunRadius: CGFloat = 300
    /// A bell curve in many small steps.
    private static let sunStops: [Gradient.Stop] = (0...32).map { step in
        let part = Double(step) / 32
        let fade = exp(-pow(part * 3, 2) / 2) * (1 - pow(part, 4))
        let rose = min(1, pow(part * 1.55, 1.5))
        return .init(color: Palette.glowSun.mix(with: Palette.glowRose, by: rose).opacity(0.9 * fade), location: part)
    }
}

/// The colours of the page and its boxes at one moment.
struct DayColours: Equatable {
    var page: Color
    var glow: Color
    var box: Color
    /// Secondary text in the boxes, and on the page.
    var quiet: Color
    var skyQuiet: Color
    /// How much of the sun shows, 0 to 1.
    var sun: Double
    /// How much it is morning, 0 to 1.
    var dawn: Double

    private static let morning = DayColours(page: Palette.pageMorning, glow: Palette.glowMorning,
                                            box: Palette.boxMorning, quiet: Palette.quietMorning,
                                            skyQuiet: Palette.skyQuietMorning, sun: 1, dawn: 1)
    fileprivate static let midday = DayColours(page: Palette.background, glow: Palette.glowMidday,
                                               box: Palette.surface, quiet: Palette.secondary,
                                               skyQuiet: Palette.secondary, sun: 0, dawn: 0)
    private static let evening = DayColours(page: Palette.background, glow: Palette.glowEvening,
                                            box: Palette.surface, quiet: Palette.secondary,
                                            skyQuiet: Palette.secondary, sun: 0, dawn: 0)

    /// Morning 04:00-11:00, midday 11:00-17:00, evening 17:00-04:00; each change blends over the hour before it.
    static func at(_ date: Date, calendar: Calendar) -> DayColours {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hours = Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
        switch hours {
        case 3..<4: return morning(turningInto: evening, by: 4 - hours)
        case 4..<10: return morning
        case 10..<11: return morning(turningInto: midday, by: hours - 10)
        case 11..<16: return midday
        case 16..<17: return midday.mix(with: evening, by: hours - 16)
        default: return evening
        }
    }

    /// The yellow goes first, then the blue: dim yellow over charcoal is brown (owner, 11 December 2026).
    private static func morning(turningInto other: DayColours, by part: Double) -> DayColours {
        var look = morning.mix(with: other, by: max(0, part * 2 - 1))
        look.sun = max(0, 1 - part * 2)
        return look
    }

    private func mix(with other: DayColours, by part: Double) -> DayColours {
        DayColours(page: page.mix(with: other.page, by: part), glow: glow.mix(with: other.glow, by: part),
                   box: box.mix(with: other.box, by: part), quiet: quiet.mix(with: other.quiet, by: part),
                   skyQuiet: skyQuiet.mix(with: other.skyQuiet, by: part), sun: sun + (other.sun - sun) * part,
                   dawn: dawn + (other.dawn - dawn) * part)
    }
}

extension EnvironmentValues {
    /// The colours of this moment, set once for the whole app by `followsTheDay`.
    @Entry var dayColours: DayColours = .midday
    /// Secondary text where it stands: on the page, or in a box.
    @Entry var quietColour: Color = Palette.secondary
    /// A soft shade behind words on the page: the morning's yellow light is behind them in dark mode.
    @Entry var wordShade: Color = .clear
}

/// Secondary text, boxes and the page, in the colours of this moment.
struct DayInk: ShapeStyle {
    enum Part { case quiet, box, page, plain(Color) }
    let part: Part

    func resolve(in environment: EnvironmentValues) -> Color {
        switch part {
        case .quiet: environment.quietColour
        case .box: environment.dayColours.box
        case .page: environment.dayColours.page
        case .plain(let colour): colour
        }
    }
}

extension ShapeStyle where Self == DayInk {
    static var quiet: DayInk { DayInk(part: .quiet) }
    static var box: DayInk { DayInk(part: .box) }
    static var page: DayInk { DayInk(part: .page) }
    static func quiet(when quiet: Bool, else colour: Color) -> DayInk { DayInk(part: quiet ? .quiet : .plain(colour)) }
    static func box(when box: Bool, else colour: Color) -> DayInk { DayInk(part: box ? .box : .plain(colour)) }
}

extension Text {
    /// The hint in a search field: the system's own grey is too pale to read on white.
    static func quiet(_ words: String) -> Text { Text(words).foregroundStyle(.quiet) }
}

extension View {
    /// The whole app's colours follow the time of day; every screen and sheet inherits them.
    func followsTheDay() -> some View { modifier(FollowsTheDay()) }

    /// A screen's page.
    func dayPage() -> some View { background { GlowBackground().ignoresSafeArea() } }

    /// A half-height sheet: the plain page colour. The morning light comes from above the screen, not from its middle.
    func halfSheet() -> some View { modifier(HalfSheet()) }

    /// A row of a system list, in the colour of boxes.
    func boxRow() -> some View { modifier(BoxRow()) }

    /// Words on the page: the soft shade behind them, where the yellow light is. In a box there is none.
    func onPage() -> some View { modifier(OnPage()) }

    /// Coloured words on the page (a warning, a link): red or gold on yellow light cannot be read, so a small blue
    /// plate is behind them. It takes no room, and fades with the light.
    func colouredOnPage() -> some View { modifier(ColouredOnPage()) }

    fileprivate func inBox(_ colours: DayColours) -> some View {
        environment(\.quietColour, colours.quiet).environment(\.wordShade, .clear)
    }
}

private struct FollowsTheDay: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    /// The app can stay open while one time of day blends into the next.
    @State private var minute = 0

    func body(content: Content) -> some View {
        let _ = minute
        let look = DayColours.at(model.now, calendar: model.calendar)
        content
            .environment(\.dayColours, look)
            .environment(\.quietColour, look.skyQuiet)
            .environment(\.wordShade, Palette.pageMorning.opacity(scheme == .dark ? look.sun : 0))
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    minute += 1
                }
            }
    }
}

private struct HalfSheet: ViewModifier {
    @Environment(\.dayColours) private var dayColours

    func body(content: Content) -> some View {
        var plain = dayColours
        plain.sun = 0
        plain.dawn = 0
        return content.inBox(plain).environment(\.dayColours, plain).presentationBackground(plain.page)
    }
}

private struct BoxRow: ViewModifier {
    @Environment(\.dayColours) private var dayColours

    func body(content: Content) -> some View {
        content.inBox(dayColours).listRowBackground(dayColours.box)
    }
}

private struct ColouredOnPage: ViewModifier {
    @Environment(\.wordShade) private var wordShade

    func body(content: Content) -> some View {
        content.background {
            RoundedRectangle(cornerRadius: 10).fill(wordShade).padding(.horizontal, -8).padding(.vertical, -4)
        }
    }
}

private struct OnPage: ViewModifier {
    @Environment(\.wordShade) private var wordShade

    func body(content: Content) -> some View {
        content.shadow(color: wordShade, radius: 8).shadow(color: wordShade, radius: 3)
    }
}

/// The Logged bar (DESIGN.md shared part 5): `ink` in light mode, `surface` in dark, with Undo and Change amount;
/// it stays 5 seconds (DR-7).
struct LoggedBar: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var textSize
    let text: String
    /// nil: a message only.
    let undo: (() -> Void)?
    let changeAmount: (() -> Void)?

    var body: some View {
        let light = scheme == .light
        let buttonColour = light ? Palette.glowEvening : Palette.action
        AdaptiveStack(spacing: 14) {
            Text(text)
                .textRole(.detail)
                .fontWeight(.semibold)
                .lineLimit(textSize.isAccessibilitySize ? nil : 2)
                .truncationMode(.middle)  // the amount at the end always shows
                .foregroundStyle(light ? Palette.background : Palette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let undo {
                Button("Undo", action: undo)
                    .textRole(.detail)
                    .fontWeight(.semibold)
                    .fixedSize(horizontal: !textSize.isAccessibilitySize, vertical: false)
                    .foregroundStyle(buttonColour)
            }
            if let changeAmount {
                Button("Change amount", action: changeAmount)
                    .textRole(.detail)
                    .fontWeight(.semibold)
                    // The words beside it wrap, never the button.
                    .fixedSize(horizontal: !textSize.isAccessibilitySize, vertical: false)
                    .foregroundStyle(buttonColour)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.box(when: !light, else: Palette.ink), in: .capsule)
    }
}

/// The top of each tab (owner, 9 Dec 2026, option A): a big title and one small plain line under it. On the closed
/// Duo the top safe area is 0 (the clock is in the side column), so the page starts `topSpace` down, not at the edge.
struct PageTitle: View {
    static let topSpace: CGFloat = 32
    /// Between the groups of a tab (DESIGN.md, Spacing).
    static let groupSpace: CGFloat = 12
    let title: String
    /// Each line is one plain line under the title (Today has two: the greeting, then the eating times).
    var lines: [String] = []
    @Environment(\.wordShade) private var wordShade

    init(title: String, line: String? = nil) {
        self.title = title
        lines = line.map { [$0] } ?? []
    }

    init(title: String, lines: [String]) {
        self.title = title
        self.lines = lines
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .textRole(.pageTitle)
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
                .shadow(color: wordShade.opacity(0.45), radius: 8)
            ForEach(lines, id: \.self) { line in
                Text(line)
                    .textRole(.detail)
                    .foregroundStyle(.quiet)
                    .onPage()
            }
            .contentTransition(.numericText())
            .animation(.smooth, value: lines)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A screen's one-line state (DR-9, DR-10), with its one button when it has one.
struct StateLine: View {
    let text: String
    var symbol: String?

    var body: some View {
        Label {
            Text(text).textRole(.body)
        } icon: {
            if let symbol { Image(systemName: symbol) }
        }
        .labelStyle(.titleAndIcon)
        .foregroundStyle(.quiet)
        .onPage()
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A warning line (DR-9): the warning colour, a warning symbol and the words; colour never alone.
struct WarningLine: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .textRole(.detail)
            .fontWeight(.semibold)
            .foregroundStyle(Palette.warning)
            .colouredOnPage()
    }
}
