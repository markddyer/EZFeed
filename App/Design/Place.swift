import SwiftUI

/// DR-31: the five tabs, one job each. The tabs share one look: the time-of-day colours (D11, DR-19). The owner, 11
/// December 2026: a strong colour for every tab "went a bit overboard ... go back to the colour system we were
/// previously using with morning, daytime and evening".
enum Place: String, CaseIterable, Sendable {
    case eat, today, plan, shopping, recipes, me
}

/// The page behind every screen, in the time-of-day colours (D11, DR-17, DR-19). In the morning every screen has the
/// same page (owner, 11 December 2026): in dark mode blue from top to bottom, with soft yellow light from above,
/// because a dark apricot is brown. At midday (sky) and in the evening (indigo) only Eat and Today have the glow: they
/// were the old Today. The glow drifts slowly, and one time of day blends into the next over an hour, never with a
/// jump. With Reduce Motion on it stays still. The worktop's grain lies over all of it (DR-41): light falls on the
/// stone, it does not hide it.
struct GlowBackground: View {
    /// Eat and Today: the glow shows at every time of day, not only in the morning.
    var allDay = false
    /// DR-42: a tab's page and a page opened from a tab have food in the screen's top right corner too.
    var topFood = false
    /// DR-42: where the page's words stand, so no food lies under them.
    var facts = PageFacts()
    @Environment(\.dayColours) private var look
    @Environment(\.glowMoves) private var glowMoves
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Reduce Motion, or a fixed clock (`-clock`, EZFeedDev's tests and screenshots: never the real app), holds the
    /// glow still. CI, 11 December 2026: on GitHub's slower machines a glow that always moves means the app never goes
    /// still, so tap-through tests waited 60 seconds at a time and ran out of time.
    static func moves(reduceMotion: Bool, clock: Date?) -> Bool { !reduceMotion && clock == nil }

    var body: some View {
        ZStack(alignment: .top) {
            look.page
            if allDay || look.dawn > 0 { drifting.opacity(allDay ? 1 : look.dawn) }
            if look.sun > 0 { sun.opacity(look.sun) }
            WorktopStone()
            WorktopGrain()
        }
        .frame(maxHeight: .infinity, alignment: .top)
        // DR-42: the food lies on the stone, under the boxes.
        .overlay { FoodOnStone(topFood: topFood, facts: facts) }
        .allowsHitTesting(false)
    }

    @ViewBuilder private var drifting: some View {
        Group {
            if glowMoves && !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                    mesh(at: context.date.timeIntervalSinceReferenceDate)
                }
            } else {
                mesh(at: 0)
            }
        }
        .frame(height: 320)
    }

    private func mesh(at t: Double) -> some View {
        let colour = look.glow
        let drift = Float(sin(t / 9)) * 0.08
        let lift = Float(cos(t / 11)) * 0.05
        return MeshGradient(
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
                                               skyQuiet: Palette.skyQuiet, sun: 0, dawn: 0)
    private static let evening = DayColours(page: Palette.background, glow: Palette.glowEvening,
                                            box: Palette.surface, quiet: Palette.secondary,
                                            skyQuiet: Palette.skyQuiet, sun: 0, dawn: 0)
    /// Every look the day has, for the contrast test.
    static let all = [morning, midday, evening]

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
    /// The glow drifts; false under a fixed clock (`GlowBackground.moves`).
    @Entry var glowMoves: Bool = true
    /// Morning, midday or evening: which food lies on the worktop (DR-42).
    @Entry var dayPart: DayPart = .midday
    /// DR-42: these words stand on the bare page, not in a box: the page keeps its food away from them.
    @Entry var onStone: Bool = true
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

/// DR-44 (owner, 14 December 2026: the cards "stick out a little bit too much now that we have a good background";
/// "very semi-translucent so that the background slightly shows through them and is diffused", but not "to the point
/// where it affects readability"): a box is frosted glass in the box's own colour. What lies under it shows through
/// a little, out of focus. He saw two levels side by side and chose the more see-through one. `strength`: how much
/// of the box is its own colour. The words in a box set it: `PlaceTests` checks them with the darkest and the lightest
/// food behind the box, and the "tap here" words need 75% (at 74% they have 4.4998 to 1 on the dark morning page).
/// With "Reduce Transparency" or "Increase Contrast" on (Settings > Accessibility) a box is plain.
struct BoxBack<Outline: Shape>: View {
    static var strength: Double { 0.75 }
    let outline: Outline
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if reduceTransparency || contrast == .increased {
            outline.fill(.box)
        } else {
            outline.fill(.ultraThinMaterial).overlay { outline.fill(.box).opacity(Self.strength) }
        }
    }
}

/// DR-44: the small plate behind words to tap. In a box the plate has the box's plain colour under it, so what shows
/// through the frosted glass never comes under its words.
struct PillBack<Outline: Shape>: ViewModifier {
    let outline: Outline
    @Environment(\.onStone) private var onStone

    func body(content: Content) -> some View {
        content.background(Palette.pill, in: outline).background(.box(when: !onStone, else: .clear), in: outline)
    }
}

extension View {
    /// DR-44: a box's back: frosted glass in the box's colour.
    func boxBack(in outline: some Shape) -> some View { background { BoxBack(outline: outline) } }

    /// DR-44: the small plate behind words to tap.
    func pillBack(in outline: some Shape) -> some View { modifier(PillBack(outline: outline)) }

    /// The whole app's colours follow the time of day; every screen and sheet inherits them.
    func followsTheDay() -> some View { modifier(FollowsTheDay()) }

    /// A screen's page. `allDay`: Eat and Today keep the glow after the morning. `topFood`: a tab's page and a page
    /// opened from a tab have food in the top right corner too (DR-42). The page learns where its words stand.
    func dayPage(allDay: Bool = false, topFood: Bool = false) -> some View {
        backgroundPreferenceValue(PageFactsKey.self) { facts in
            GlowBackground(allDay: allDay, topFood: topFood, facts: facts).ignoresSafeArea()
        }
    }

    /// A half-height sheet: the plain page colour. The morning light comes from above the screen, not from its middle.
    func halfSheet() -> some View { modifier(HalfSheet()) }

    /// A row of a system list, in the colour of boxes.
    func boxRow() -> some View { modifier(BoxRow()) }

    /// Words on the page: the soft shade behind them, where the yellow light is. In a box there is none.
    func onPage() -> some View { modifier(OnPage()) }

    /// Words to tap that stand on the page: a small plate behind them, so they can be read on the light. It takes no
    /// room. DR-41: the plate has the page's plain colour under it, so the stone does not show through its words.
    func colouredOnPage() -> some View {
        background {
            RoundedRectangle(cornerRadius: 10).fill(Palette.pill)
                .background(.page, in: .rect(cornerRadius: 10))
                .padding(.horizontal, -8).padding(.vertical, -4)
        }
    }

    /// DR-45: buttons pinned under a page that scrolls. Nothing is behind them: the stone shows there, and the page's
    /// rows fade out above them (`fadesAtFoot()`).
    func pinnedBottom() -> some View { padding(.horizontal, 16).padding(.vertical, FootFade.into) }

    /// DR-45: the rows of a page that scrolls fade out at its foot. For a `ScrollView` or a `List`, before the page
    /// and the pinned bar are set on it; a `PageColumn` does it by itself.
    func fadesAtFoot() -> some View { mask { FootFade() } }

    /// Inside a box: its own quiet colour, and no shade. Its words do not stand on the stone (DR-42).
    func inBox(_ colours: DayColours) -> some View {
        environment(\.quietColour, colours.quiet).environment(\.wordShade, .clear).environment(\.onStone, false)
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
            .environment(\.glowMoves, GlowBackground.moves(reduceMotion: false, clock: model.launch.clock))
            .environment(\.dayPart, DayPart.at(model.now, calendar: model.calendar))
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
        content.inBox(dayColours).listRowBackground(BoxBack(outline: Rectangle()))
    }
}

private struct OnPage: ViewModifier {
    @Environment(\.wordShade) private var wordShade

    func body(content: Content) -> some View {
        content.shadow(color: wordShade, radius: 8).shadow(color: wordShade, radius: 3)
    }
}

/// DR-45 (owner, 14 December 2026: the plain band behind "Log food" made "quite a jarring vertical line" on the open
/// phone; "the background is so nice that it should be more visible"): the rows of a page that scrolls fade out at
/// its foot: above what is pinned under the page, or above the screen's bottom edge. Only the rows fade. The page
/// behind them (stone, food) does not, so nothing pinned needs a band behind it. The boxes' frosted glass still sees
/// the page through this (checked by eye and by colour, 14 December 2026).
struct FootFade: View {
    /// The rows fade out over this height.
    static let height: CGFloat = 28
    /// Pinned buttons start this far under the top of their bar (`pinnedBottom()`): the rows are gone there.
    static let into: CGFloat = 8

    /// From the foot up: the height with no row, then the height of the fade. `under`: what is pinned under the page,
    /// with the screen's own bottom edge (the page's bottom safe area).
    static func parts(under: CGFloat) -> (gone: CGFloat, fade: CGFloat) { (max(0, under - into), height) }

    /// How much of a row at `y` shows, 0 to 1, when the rows are gone from `foot` down.
    static func shows(at y: CGFloat, foot: CGFloat) -> Double { Double(min(1, max(0, (foot - y) / height))) }

    var body: some View {
        GeometryReader { proxy in
            let parts = Self.parts(under: proxy.safeAreaInsets.bottom)
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: parts.fade)
                Color.clear.frame(height: parts.gone)
            }
            // The boxes' shadows at the sides stay whole.
            .padding(.horizontal, -16)
            .ignoresSafeArea()
        }
    }
}

extension Color {
    /// A colour from its hex number in DESIGN.md.
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
