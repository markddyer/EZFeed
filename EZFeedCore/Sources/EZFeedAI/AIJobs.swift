import Foundation

/// The AI jobs (N11, N12). Raw values are stable: they are written in the AI job log.
public enum AIJob: String, CaseIterable, Sendable, Codable {
    case recipeCheck
    /// E10: a page with no `Recipe` data: one Haiku request picks a food and grams for each copied line.
    case recipeMatch
    /// Type it, and the first-run kitchen list, which is read the same way (DR-11).
    case typedMeal
    /// N2: the second half of a typed meal: a food for each item from its short list.
    case mealPick
    case labelPhoto
    case packetMatch
    case fridgePhoto
    /// The second half of a fridge photo, picked the same way as a typed meal's items.
    case fridgePick
    case hunt

    /// DR-28: the second request of one job. Its cost counts, but it is not another job done.
    public var isSecondHalf: Bool { self == .mealPick || self == .fridgePick }

    /// N11: which model tier does the job. `AIModels.swift` in the app names the model for each tier.
    public var tier: AITier {
        switch self {
        case .typedMeal, .mealPick, .packetMatch, .recipeMatch, .fridgePick: .quick
        case .recipeCheck, .labelPhoto, .fridgePhoto, .hunt: .careful
        }
    }

    /// N12: when a failed job tries again.
    public var retry: AIRetry {
        switch self {
        case .recipeCheck, .recipeMatch: .whenSignalReturns(limit: 3, within: 24 * 60 * 60)
        case .typedMeal, .mealPick, .labelPhoto: .whenSignalReturns(limit: nil, within: nil)
        case .packetMatch: .nextAppOpen
        case .fridgePhoto, .fridgePick: .never
        case .hunt: .nextWeek
        }
    }

    /// DR-28: the lines of the "AI use" page.
    public var useGroup: AIUseGroup {
        switch self {
        case .recipeCheck, .recipeMatch: .recipeChecks
        case .typedMeal, .mealPick: .typedMeals
        case .labelPhoto, .fridgePhoto, .fridgePick: .photos
        case .packetMatch: .packetMatches
        case .hunt: .hunt
        }
    }

    /// Plain words for the log lines.
    public var words: String {
        switch self {
        case .recipeCheck: "recipe check"
        case .recipeMatch: "recipe match"
        case .typedMeal: "typed meal"
        case .mealPick: "typed meal's foods"
        case .labelPhoto: "label photo"
        case .packetMatch: "packet match"
        case .fridgePhoto: "fridge photo"
        case .fridgePick: "fridge photo's foods"
        case .hunt: "weekly hunt"
        }
    }
}

/// N11: two model tiers.
public enum AITier: String, CaseIterable, Sendable, Codable {
    /// Claude Haiku 5.5.
    case quick
    /// Claude Sonnet 5.5.
    case careful

    /// N11: US dollars per million tokens, as of 8 December 2026 (the plan's table; check the Console if they
    /// change). Input, then output.
    public var dollarsPerMillion: (input: Double, output: Double) {
        switch self {
        case .quick: (0.10, 0.50)
        case .careful: (2.00, 10.00)
        }
    }

    public func cost(tokensIn: Int, tokensOut: Int) -> Double {
        let price = dollarsPerMillion
        return (Double(tokensIn) * price.input + Double(tokensOut) * price.output) / 1_000_000
    }
}

/// N12's retry column.
public enum AIRetry: Sendable, Equatable {
    /// Tries again when the app next has signal; `limit` tries within `within` seconds (nil: no limit).
    case whenSignalReturns(limit: Int?, within: TimeInterval?)
    case nextAppOpen
    case nextWeek
    case never
}

/// E12: a busy answer (429 or 529, which the package reports alike with no wait time) waits 30 seconds, 2 minutes,
/// then 10 minutes; after that the job follows its N12 row.
public enum BusyWaits {
    public static let waits: [TimeInterval] = [30, 120, 600]

    /// The wait before busy retry `number` (1, 2 or 3), or nil when the waits are used up.
    public static func wait(beforeRetry number: Int) -> TimeInterval? {
        waits.indices.contains(number - 1) ? waits[number - 1] : nil
    }
}

/// The DR-28 groups on the "AI use" page.
public enum AIUseGroup: String, CaseIterable, Sendable {
    case recipeChecks, typedMeals, photos, packetMatches, hunt
}

/// One line of the AI job log (CEO Section 8, DR-28, DX11): job, model, tokens, result, time, and for a failure its
/// code, status, request ID, try number and next try. Never page text, typed words, photos or profile details: this
/// type has no field that could hold them.
public struct AIJobLogEntry: Sendable, Codable, Equatable {
    public var job: AIJob
    public var model: String
    public var tokensIn: Int
    public var tokensOut: Int
    /// nil for a success.
    public var failure: AIFailure?
    public var at: Date
    /// Busy retries: "try 2 of 3". 0 when not a retry.
    public var tryNumber: Int
    public var tryLimit: Int
    public var nextTry: Date?
    /// The hunt's cost as the service gives it (its searches cost money too); nil for every other job.
    public var dollars: Double?

    public init(job: AIJob, model: String, tokensIn: Int = 0, tokensOut: Int = 0, failure: AIFailure? = nil, at: Date,
                tryNumber: Int = 0, tryLimit: Int = 0, nextTry: Date? = nil, dollars: Double? = nil) {
        self.job = job
        self.model = model
        self.tokensIn = tokensIn
        self.tokensOut = tokensOut
        self.failure = failure
        self.at = at
        self.tryNumber = tryNumber
        self.tryLimit = tryLimit
        self.nextTry = nextTry
        self.dollars = dollars
    }

    /// Estimated US dollars (DR-28: an estimate; the exact bill is on the Console).
    public var cost: Double { dollars ?? job.tier.cost(tokensIn: tokensIn, tokensOut: tokensOut) }

    /// The log line (DX11), for the dev log and Xcode's console:
    /// `ai: label photo waits (AI_BUSY): status not given, request req_1, try 2 of 3, next try 14:02:30`.
    public func line(calendar: Calendar) -> String {
        guard let failure else {
            return "ai: \(job.words) ok: \(model), \(tokensIn) in, \(tokensOut) out"
        }
        // A refused answer says why; an API error says its status.
        var parts = failure.reason.map { [$0] } ?? []
        if failure.reason == nil || failure.status != nil {
            parts.append(failure.status.map { "status \($0)" } ?? "status not given")
        }
        if let id = failure.requestID { parts.append("request \(id)") }
        if tryLimit > 0 { parts.append("try \(tryNumber) of \(tryLimit)") }
        if let nextTry { parts.append("next try \(Self.clock(nextTry, calendar: calendar))") }
        let verb = nextTry == nil ? "failed" : "waits"
        return "ai: \(job.words) \(verb) (\(failure.code.rawValue)): " + parts.joined(separator: ", ")
    }

    static func clock(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        return String(format: "%02d:%02d:%02d", parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0)
    }
}

/// DR-28: the month's estimate for the "AI use" page, summed from the AI job log.
public struct AIUseSummary: Sendable, Equatable {
    public struct Line: Sendable, Equatable {
        public var group: AIUseGroup
        public var count: Int
        public var cost: Double
    }

    public var total: Double
    /// Only groups used this month, in the page's order.
    public var lines: [Line]
    /// N12, DR-29: set while the latest budget error's date is still ahead.
    public var pausedUntil: Date?

    public init(log: [AIJobLogEntry], now: Date, calendar: Calendar) {
        let month = calendar.dateInterval(of: .month, for: now)
        let thisMonth = log.filter { month?.contains($0.at) ?? false }
        var lines: [Line] = []
        for group in AIUseGroup.allCases {
            let entries = thisMonth.filter { $0.job.useGroup == group }
            // A job counts once it ran: failed tries that used no tokens cost nothing and are not jobs done.
            let done = entries.filter { $0.failure == nil && !$0.job.isSecondHalf }
            let cost = entries.reduce(0) { $0 + $1.cost }
            if !done.isEmpty || cost > 0 { lines.append(Line(group: group, count: done.count, cost: cost)) }
        }
        self.lines = lines
        total = lines.reduce(0) { $0 + $1.cost }
        let lastBudget = log.filter { $0.failure?.code == .budget }.max { $0.at < $1.at }
        let lastSuccess = log.filter { $0.failure == nil }.max { $0.at < $1.at }
        if let lastBudget, let until = lastBudget.failure?.pausedUntil, until > now,
           (lastSuccess?.at ?? .distantPast) < lastBudget.at {
            pausedUntil = until
        } else {
            pausedUntil = nil
        }
    }
}
