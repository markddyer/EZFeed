#if EZFEED_DEV
import Foundation

/// EZFeedDev's launch flags (DX5), for screenshots and tests with made-up data only:
///
///     -sampleData day|week|empty|kitchen   made-up data in memory, with iCloud and AI off (kitchen: first run)
///     -aiRecorded                  recorded AI answers instead of Claude (tests; no cost)
///     -openScreen eat|today|plan|shopping|recipes|me|styles|aiUse|recipe
///     -clock 2026-12-08T08:30      a fixed local time
///
/// Any one flag turns sample mode on; `-sampleData day` is the default. In zsh pass the flags as
/// an array (`ARGS=(-sampleData day)`, then `"${ARGS[@]}"`): a plain string arrives as one word.
enum SampleLaunch {
    struct Problem: Error, Equatable {
        let line: String
    }

    static func parse(_ arguments: [String]) -> Result<AppLaunch?, Problem> {
        var sample: SampleData?
        var screen: AppScreen?
        var clock: Date?
        var seen = false

        var index = arguments.startIndex
        while index < arguments.endIndex {
            let flag = arguments[index]
            guard ["-sampleData", "-openScreen", "-clock"].contains(flag) else {
                index += 1
                continue
            }
            seen = true
            let next = arguments.index(after: index)
            guard next < arguments.endIndex else {
                return .failure(Problem(line: "SAMPLE_FLAG_BAD: \(flag) has no value. fix: add one, e.g. \(example(flag))"))
            }
            let value = arguments[next]
            switch flag {
            case "-sampleData":
                guard let data = SampleData(rawValue: value) else {
                    return .failure(Problem(line: "SAMPLE_FLAG_BAD: -sampleData \(value). fix: use \(choices(SampleData.allCases))"))
                }
                sample = data
            case "-openScreen":
                guard let open = AppScreen(rawValue: value) else {
                    return .failure(Problem(line: "SAMPLE_FLAG_BAD: -openScreen \(value). fix: use \(choices(AppScreen.allCases))"))
                }
                screen = open
            default:
                guard let time = localTime(value) else {
                    return .failure(Problem(line: "SAMPLE_FLAG_BAD: -clock \(value). fix: use \(example(flag))"))
                }
                clock = time
            }
            index = arguments.index(after: next)
        }

        guard seen else { return .success(nil) }
        // These alone open the made-up week, which has the plan and the made-up recipes.
        let needsWeek: [AppScreen?] = [.plan, .shopping, .recipes, .recipe]
        return .success(AppLaunch(sample: sample ?? (needsWeek.contains(screen) ? .week : .day), screen: screen ?? .eat,
                                  clock: clock))
    }

    /// Prints one line to the app's output, where `tools/show-screen.sh` reads it.
    static func say(_ line: String) {
        print(line)
        fflush(stdout)
    }

    private static func localTime(_ text: String) -> Date? {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_GB_POSIX")
        format.timeZone = .current
        format.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return format.date(from: text)
    }

    private static func example(_ flag: String) -> String {
        switch flag {
        case "-sampleData": return "-sampleData day"
        case "-openScreen": return "-openScreen eat"
        default: return "-clock 2026-12-08T08:30"
        }
    }

    private static func choices<T: RawRepresentable>(_ all: [T]) -> String where T.RawValue == String {
        all.map(\.rawValue).joined(separator: ", ")
    }
}
#endif
