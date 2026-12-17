#if EZFEED_DEV
import SwiftUI

/// EZFeedDev's design check (Design T2): every text style and every colour token, in the current
/// look and text size. Open with `-openScreen styles`.
struct StylesPage: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(TextRole.allCases, id: \.self) { role in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: sample(role)).textRole(role).foregroundStyle(Palette.ink)
                        Text(verbatim: role.rawValue).textRole(.small).foregroundStyle(Palette.secondary)
                    }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                    ForEach(Palette.all, id: \.name) { token in
                        VStack(alignment: .leading, spacing: 4) {
                            RoundedRectangle(cornerRadius: 10)
                                .fill(token.color)
                                .stroke(Palette.ink.opacity(0.2), lineWidth: 1)
                                .frame(height: 36)
                            Text(verbatim: token.name).textRole(.small).foregroundStyle(Palette.ink)
                        }
                    }
                }
                Text(verbatim: "Log it")
                    .textRole(.headline)
                    .foregroundStyle(Palette.onAction)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Palette.action, in: RoundedRectangle(cornerRadius: 14))
            }
            .padding(16)
        }
        .background(GlowBackground(allDay: true).ignoresSafeArea())
    }

    private func sample(_ role: TextRole) -> String {
        switch role {
        case .pageTitle: "Eat now"
        case .foodName: "Red lentil soup"
        case .sectionTitle: "My recipes"
        case .answer: "Greek yoghurt and berries"
        case .headline: "1,140 / 2,500 kcal · 48 / 50 g protein"
        case .body: "Nothing logged today."
        case .detail: "2 min · no washing up · 180 kcal"
        case .small: "Vitamin data: 85% of today"
        case .ringNumber: "1,140"
        }
    }
}
#endif
