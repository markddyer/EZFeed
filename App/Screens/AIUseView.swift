import EZFeedAI
import SwiftUI

/// DR-28, DR-29, Design T15: Me > Settings > "AI use". The month's estimate from the AI job log, then the jobs by type
/// with count and cost. While AI is paused, the N12 line sits at the top of this page and nowhere else.
struct AIUseView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let summary = AIUseSummary(log: model.gateway.log.entries, now: model.now, calendar: model.calendar)
        List {
            if let until = summary.pausedUntil {
                WarningLine(text: Words.aiPaused(until: until))
                    .listRowBackground(Color.clear)
            }
            Text(Words.aiThisMonth(summary.total))
                .textRole(.headline)
                .foregroundStyle(Palette.ink)
                .listRowBackground(Color.clear)
            ForEach(summary.lines, id: \.group) { line in
                HStack {
                    Text(Words.aiGroup(line.group)).textRole(.body).foregroundStyle(Palette.ink)
                    Spacer()
                    Text("\(line.count) · US$\(Words.number(line.cost, digits: 2))")
                        .textRole(.detail).foregroundStyle(Palette.secondary)
                }
                .listRowBackground(Palette.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.background)
        .navigationTitle(ScreenLines.aiUse)
    }
}
