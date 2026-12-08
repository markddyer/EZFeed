import EZFeedRules
import Foundation
@testable import EZFeedDev

/// Every test runs on London time, so food days and clock changes are the owner's.
let london: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/London")!
    return calendar
}()

/// A local London time, "2026-12-08T08:30".
func at(_ text: String) -> Date {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_GB_POSIX")
    formatter.timeZone = london.timeZone
    formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
    return formatter.date(from: text)!
}

/// The project folder, read from the host disk (the simulator can read it).
let projectRoot = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

/// An AppModel on the made-up sample data, in memory (DX5), at a fixed time.
@MainActor
func sampleModel(_ sample: SampleData = .day, clock: String = "2026-12-08T12:30") async -> AppModel {
    let model = AppModel(launch: AppLaunch(sample: sample, screen: .today, clock: at(clock)), calendar: london)
    await model.start()
    return model
}
