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
    let padding: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: .rect(cornerRadius: 22))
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
                .foregroundStyle(Palette.secondary)
        }
        .frame(width: size.isAccessibilitySize ? nil : 52, alignment: .leading)
    }
}

/// Stands in for a food photo until recipes and packets bring their own (step 3 and 4): the first letter on a soft
/// tile. 36 pt in rows, 28 pt in Recent chips; corners 10 pt.
struct FoodThumb: View {
    let name: String
    var size: CGFloat = 36

    private static let tints: [Color] = [Palette.glowMorning, Palette.glowMidday, Palette.glowEvening]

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

/// The time-of-day glow at the top of Today (D11, DR-17, DR-19): apricot in the morning, sky at midday, indigo in
/// the evening. It drifts slowly and blends from one time of day to the next over an hour, never with a jump. With
/// Reduce Motion on it stays still.
struct GlowBackground: View {
    /// The time the colours follow (the sample clock in EZFeedDev).
    let time: Date
    let calendar: Calendar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let colour = Self.colour(at: time, calendar: calendar)
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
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
        .frame(maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
    }

    /// Morning 04:00-11:00, midday 11:00-17:00, evening 17:00-04:00; each change blends over the hour before it.
    static func colour(at date: Date, calendar: Calendar) -> Color {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hours = Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
        func blend(_ from: Color, _ to: Color, start: Double) -> Color? {
            guard hours >= start, hours < start + 1 else { return nil }
            return from.mix(with: to, by: hours - start)
        }
        if let mixed = blend(Palette.glowEvening, Palette.glowMorning, start: 3) { return mixed }
        if let mixed = blend(Palette.glowMorning, Palette.glowMidday, start: 10) { return mixed }
        if let mixed = blend(Palette.glowMidday, Palette.glowEvening, start: 16) { return mixed }
        switch hours {
        case 4..<10: return Palette.glowMorning
        case 10..<16: return Palette.glowMidday
        default: return Palette.glowEvening
        }
    }
}

/// The Logged bar (DESIGN.md shared part 5): `ink` in light mode, `surface` in dark, with Undo and Change amount;
/// it stays 5 seconds (DR-7).
struct LoggedBar: View {
    @Environment(\.colorScheme) private var scheme
    let text: String
    /// nil: a message only.
    let undo: (() -> Void)?
    let changeAmount: (() -> Void)?

    var body: some View {
        let light = scheme == .light
        let buttonColour = light ? Palette.glowEvening : Palette.action
        AdaptiveStack(spacing: 14) {
            Text(text)
                .textRole(.headline)
                .foregroundStyle(light ? Palette.background : Palette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let undo {
                Button("Undo", action: undo)
                    .textRole(.headline)
                    .foregroundStyle(buttonColour)
            }
            if let changeAmount {
                Button("Change amount", action: changeAmount)
                    .textRole(.headline)
                    .foregroundStyle(buttonColour)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(light ? Palette.ink : Palette.surface, in: .capsule)
    }
}

/// The top of each tab (owner, 9 Dec 2026, option A): a big title and one small plain line under it. On the closed
/// Duo the top safe area is 0 (the clock is in the side column), so the page starts `topSpace` down, not at the edge.
struct PageTitle: View {
    static let topSpace: CGFloat = 32
    let title: String
    /// Each line is one plain line under the title (Today has two: the greeting, then the eating times).
    var lines: [String] = []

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
            ForEach(lines, id: \.self) { line in
                Text(line)
                    .textRole(.detail)
                    .foregroundStyle(Palette.secondary)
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
        .foregroundStyle(Palette.secondary)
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
    }
}
