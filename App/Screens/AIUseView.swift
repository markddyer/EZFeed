import EZFeedAI
import SwiftUI

/// DR-28, DR-29, Design T15: Me > Settings > "AI use". The month's estimate from the AI job log, then the jobs by type
/// with count and cost. While AI is paused, the N12 line sits at the top of this page and nowhere else.
struct AIUseView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let summary = AIUseSummary(log: model.gateway.log.entries, now: model.now, calendar: model.calendar)
        SubPage(title: ScreenLines.aiUse, line: Words.aiThisMonth(summary.total)) {
            if let until = summary.pausedUntil { WarningLine(text: Words.aiPaused(until: until)) }
            if !summary.lines.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(summary.lines.enumerated()), id: \.element.group) { index, line in
                        HStack {
                            Text(Words.aiGroup(line.group)).textRole(.body).foregroundStyle(Palette.ink)
                            Spacer()
                            Text("\(line.count) · US$\(Words.number(line.cost, digits: 2))")
                                .textRole(.detail).foregroundStyle(.quiet)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 50)
                        if index < summary.lines.count - 1 { RowLine(inset: 14) }
                    }
                }
                .surface(padding: 0)
            }
        }
    }
}
