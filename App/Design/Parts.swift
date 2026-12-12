import EZFeedRules
import SwiftUI

// The shared parts from DESIGN.md ("Shared parts", "Depth", "Corners", DR-15, DR-17, DR-22).

extension View {
    /// A box or list surface (DR-15): white with a 1 pt edge and a soft shadow in light mode; #28241F with no shadow in
    /// dark mode, blue in the morning. Corners 22 pt.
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

/// Main buttons: `action` fill, `onAction` text, 54 pt high, 16 pt corners (DR-20: "tap here" colour).
struct FilledButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textRole(.headline)
            .foregroundStyle(Palette.onAction)
            .padding(.vertical, 6)  // room at very large text; at the usual sizes 54 pt is still taller
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, 12)
            .background(Palette.action.opacity(isEnabled ? 1 : 0.4), in: .rect(cornerRadius: 16))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

/// "Something else", "Log food" and other second choices: outlined.
struct OutlinedButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textRole(.headline)
            .foregroundStyle(Palette.ink)
            .padding(.vertical, 6)  // room at very large text; at the usual sizes 54 pt is still taller
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, 12)
            .background(Palette.ghost, in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Palette.ghostEdge, lineWidth: 1.5))
            .contentShape(.rect(cornerRadius: 16))
            .opacity(configuration.isPressed ? 0.7 : isEnabled ? 1 : 0.5)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

/// The small capsule at the end of a list row ("Swap", "Ate it").
struct CapsuleButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textRole(.detail)
            .fontWeight(.semibold)
            .foregroundStyle(Palette.link)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Palette.pill, in: .capsule)
            .contentShape(.capsule)
            .opacity(configuration.isPressed ? 0.7 : isEnabled ? 1 : 0.4)
    }
}

/// A big button with a picture (DR-31, shared part 3): "Type it", "Scan", "Ideas from my fridge".
struct BigTileStyle: ButtonStyle {
    let colour: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(PictureOverWords())
            .textRole(.headline)
            .foregroundStyle(.white)
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 104)
            .background(colour, in: .rect(cornerRadius: 22))
            .contentShape(.rect(cornerRadius: 22))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }

    private struct PictureOverWords: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            VStack(spacing: 10) {
                configuration.icon.font(.system(size: 30, weight: .semibold))
                configuration.title.multilineTextAlignment(.center)
            }
        }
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

/// Rows of one kind in one surface with thin lines between them (DR-15). `inset`: where the line starts.
struct RowList<Item: Identifiable, Row: View>: View {
    let items: [Item]
    var inset: CGFloat = 68
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                row(item)
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 2)
                if index < items.count - 1 { RowLine(inset: inset) }
            }
        }
        .surface(padding: 0)
    }
}

/// The thin line between two rows (DR-15). `inset`: it starts under the words, not under the picture.
struct RowLine: View {
    var inset: CGFloat = 0

    var body: some View { Palette.edge.frame(height: 1).padding(.leading, inset).accessibilityHidden(true) }
}

/// The window's shape (DR-21): it follows the window's size and the fold, never the hinge angle.
enum DuoShape: Equatable {
    case closed, open, laptop(CGRect)

    /// Wide enough for two halves: the open inner screen (951 pt), not the closed one (466 pt) or side by side.
    static let twoHalvesWidth: CGFloat = 700

    static func of(size: CGSize, fold: CGRect?) -> DuoShape {
        if let fold, fold.width > fold.height { return .laptop(fold) }
        return size.width >= twoHalvesWidth ? .open : .closed
    }

    static func of(_ proxy: GeometryProxy) -> DuoShape {
        of(size: proxy.size, fold: proxy.reservedRegions(kind: .division).first?.frame)
    }
}

/// One column of a tab, which scrolls.
struct PageColumn<Content: View>: View {
    /// The page's top space; the half below the fold (laptop pose) starts close under the fold.
    var top: CGFloat = PageTitle.topSpace
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PageTitle.groupSpace, content: content)
                .padding(.horizontal, 16)
                .padding(.top, top)
                .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }
}

extension View {
    /// A row in a page column that scrolls sideways: as wide as the column with its margins, and cut there. Without the
    /// cut, iOS draws it on under the buttons of the side bar (D12). The cut leaves room for the boxes' shadows.
    func sidewaysRow() -> some View {
        mask { Rectangle().padding(.vertical, -12) }.padding(.horizontal, -16)
    }
}

/// A tab's page: one column; on the open Duo two halves, split round the fold (DR-21). `first(true)`: the phone is open
/// (with `wide`, one column across the whole screen; else a second half beside it).
struct TabPage<First: View, Second: View>: View {
    /// Eat and Today keep the glow after the morning (DR-19).
    var allDay = false
    /// DR-33: one column across the open screen, which places its own two columns with `FoldColumns`.
    var wide = false
    @ViewBuilder let first: (_ open: Bool) -> First
    @ViewBuilder let second: () -> Second

    var body: some View {
        GeometryReader { proxy in
            let shape = DuoShape.of(proxy)
            Group {
                if shape == .open, wide {
                    PageColumn(top: PageTitle.topUnderBar) { first(true) }
                        .environment(\.fold, proxy.reservedRegions(kind: .division, options: .includeInactive).first?.frame)
                } else if shape == .open {
                    ArrangementView {
                        PageColumn(top: PageTitle.topUnderBar) { first(true) }
                    } secondary: {
                        PageColumn(top: PageTitle.topUnderBar) { second() }
                    }
                    .arrangementViewStyle(.split.axes(.horizontal))
                } else {
                    PageColumn(top: PageTitle.topUnderBar) { first(false) }
                }
            }
            .smoothChange(shape)
        }
        .dayPage(allDay: allDay)
    }
}

extension EnvironmentValues {
    /// DR-33: where the fold is on a wide tab page, in the page's own points (open flat it is there, but inactive).
    @Entry var fold: CGRect?
}

/// DR-33: two columns on a wide page, one each side of the fold, so no words sit on it (Apple: lists do not move
/// round the fold by themselves). With no fold known, two equal columns.
struct FoldColumns<Left: View, Right: View>: View {
    @Environment(\.fold) private var fold
    @ViewBuilder let left: () -> Left
    @ViewBuilder let right: () -> Right

    var body: some View {
        HStack(alignment: .top, spacing: fold?.width ?? 40) {
            // The page column starts 16 points in.
            if let fold { left().frame(width: max(fold.minX - 16, 0)) } else { left().frame(maxWidth: .infinity) }
            right().frame(maxWidth: .infinity)
        }
    }
}

/// A page opened from a tab: its name at the top, in the same place as a tab's.
struct SubPage<Content: View>: View {
    let title: String
    var line: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        PageColumn(top: PageTitle.topUnderBar) {
            PageTitle(title: title, line: line)
            content()
        }
        .dayPage()
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The top of a half-height sheet: its name and a round close button.
struct SheetTitle: View {
    @Environment(\.dismiss) private var dismiss
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            Text(text).textRole(.answer).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Button("Close", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .textRole(.headline)
                .foregroundStyle(Palette.ink)
                .frame(width: 44, height: 44)
                .background(.box, in: .circle)
                .contentShape(.circle)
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
                .foregroundStyle(isToday || chosen ? Palette.link : Palette.ink)
            Text(isToday ? "Today" : start.formatted(.dateTime.day()))
                .textRole(.small)
                .foregroundStyle(.quiet)
        }
        .frame(width: size.isAccessibilitySize ? nil : 52, alignment: .leading)
    }
}

extension Text {
    /// The hint in a search field: the system's own grey is too pale to read on white.
    static func quiet(_ words: String) -> Text { Text(words).foregroundStyle(.quiet) }
}

/// The Logged bar (DESIGN.md shared part 5), with Undo and Change amount; it stays 5 seconds (DR-7). A solid dark bar
/// with light words in both modes, so nothing behind it shows through.
struct LoggedBar: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.dayColours) private var dayColours
    let text: String
    /// nil: a message only.
    let undo: (() -> Void)?
    let changeAmount: (() -> Void)?

    var body: some View {
        AdaptiveStack(spacing: 14) {
            Text(text)
                .textRole(.detail)
                .fontWeight(.semibold)
                .lineLimit(textSize.isAccessibilitySize ? nil : 2)
                .truncationMode(.middle)  // the amount at the end always shows
                .foregroundStyle(Palette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let undo { button("Undo", undo) }
            if let changeAmount { button("Change amount", changeAmount) }
        }
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(scheme == .dark ? dayColours.box.mix(with: .white, by: 0.12) : Palette.ink, in: .capsule)
    }

    private func button(_ words: String, _ action: @escaping () -> Void) -> some View {
        Button(words, action: action)
            .textRole(.detail)
            .fontWeight(.semibold)
            // The words beside it wrap, never the button.
            .fixedSize(horizontal: !textSize.isAccessibilitySize, vertical: false)
            .foregroundStyle(Palette.link)
    }
}

/// The top of each tab (owner, 9 Dec 2026, option A): a big title and one small plain line under it. On the closed
/// Duo the top safe area is 0 (the clock is in the side column), so the page starts `topSpace` down, not at the edge.
struct PageTitle: View {
    static let topSpace: CGFloat = 32
    /// The same place on a page with buttons in the system's bar, which takes 20 pt of it.
    static let topUnderBar: CGFloat = 12
    /// Between the groups of a tab (DESIGN.md, Spacing).
    static let groupSpace: CGFloat = 18
    let title: String
    /// Each line is one plain line under the title.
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

/// A warning line (DR-9): the warning colour, a warning symbol and the words; colour never alone. It stands on its own
/// plate, so it can be read on any page (DR-31).
struct WarningLine: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .textRole(.detail)
            .fontWeight(.semibold)
            .foregroundStyle(Palette.warning)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Palette.warningFill, in: .rect(cornerRadius: 14))
    }
}
