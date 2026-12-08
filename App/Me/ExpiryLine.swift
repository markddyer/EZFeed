import Foundation

/// E27, ENG-T19: a TestFlight build stops opening 90 days after it was built. From day 80, Me shows
/// "Expires 3 March: update in TestFlight."
enum ExpiryLine {
    static let warnFromDay = 80
    static let lifeDays = 90

    static func line(buildDate: Date?, now: Date, calendar: Calendar) -> String? {
        guard let buildDate,
              let age = calendar.dateComponents([.day], from: calendar.startOfDay(for: buildDate),
                                                to: calendar.startOfDay(for: now)).day,
              age >= warnFromDay,
              let expires = calendar.date(byAdding: .day, value: lifeDays, to: buildDate)
        else { return nil }
        let date = expires.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "en_GB")))
        return "Expires \(date): update in TestFlight."
    }

    /// The date the build script wrote into the app (project.yml, "Build date"); nil if it is missing.
    static let buildDate: Date? = {
        guard let url = Bundle.main.url(forResource: "build-date", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8)
        else { return nil }
        return try? Date(text.trimmingCharacters(in: .whitespacesAndNewlines),
                         strategy: .iso8601.year().month().day())
    }()
}
