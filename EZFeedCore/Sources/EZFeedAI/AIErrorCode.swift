import Foundation

/// DX11, DX-T4: the fixed code each failed or waiting AI job keeps in the AI job log. `CLAUDE.md` lists each code
/// with its N12 row and its fix. Raw values are stable: they are written in the log.
public enum AIErrorCode: String, CaseIterable, Sendable, Codable {
    /// N12: no signal.
    case noSignal = "AI_NO_SIGNAL"
    /// N12: the request took too long.
    case timeout = "AI_TIMEOUT"
    /// N12: App Attest failed (or this phone cannot attest).
    case attest = "AI_ATTEST"
    /// N12: the EZFeed spend cap is reached or the credits are used up.
    case budget = "AI_BUDGET"
    /// E12: busy or overloaded (429 and 529 arrive alike).
    case busy = "AI_BUSY"
    /// CEO-8 (1): an answer cut off at its limit, unreadable in the expected shape, or a refusal.
    case badAnswer = "AI_BAD_ANSWER"
    /// CEO-8 (2): a line, item or label value sent did not come back answered.
    case checkFailed = "AI_CHECK_FAILED"
    /// The simulator has no development key in `Config/Local.xcconfig`.
    case noDevKey = "AI_NO_DEV_KEY"
}

/// What the app's gateway saw, in plain terms, so the core needs no package types (E47, E51). The gateway maps the
/// package's errors onto these.
public enum AIErrorKind: Sendable, Equatable {
    case noSignal
    case timeout
    /// The package's `rateLimited`: 429 or 529, with no status and no wait time.
    case rateLimited
    case attestFailed
    case attestUnsupported
    case missingCredential
    case refused
    case cutOff
    case unreadable
    /// Any other error the package passes on, with its text.
    case other
}

/// One failure, ready for the AI job log: code, the HTTP status when known, Anthropic's request ID when the error text
/// carries it, and for a budget error the day AI comes back.
public struct AIFailure: Error, Sendable, Equatable, Codable {
    public var code: AIErrorCode
    /// nil means "status not given" (busy errors never give one).
    public var status: Int?
    public var requestID: String?
    /// N12: "AI paused until [date]". Set for `AI_BUDGET` only.
    public var pausedUntil: Date?
    /// DX11: why the answer checks refused an answer ("2 of 19 lines not answered (17, 18)"). Only the checks' own
    /// fixed words and numbers, never the answer's or the page's text.
    public var reason: String?

    public init(code: AIErrorCode, status: Int? = nil, requestID: String? = nil, pausedUntil: Date? = nil,
                reason: String? = nil) {
        self.code = code
        self.status = status
        self.requestID = requestID
        self.pausedUntil = pausedUntil
        self.reason = reason
    }

    /// N12 error mapping. A budget error is found by its words first, whatever kind it arrived as: the API names the
    /// spend limit or the credit balance (recorded errors in the tests).
    public static func classify(kind: AIErrorKind, text: String, now: Date, calendar: Calendar) -> AIFailure {
        let requestID = Self.requestID(in: text)
        let status = Self.status(in: text)
        if Self.isBudget(text) {
            return AIFailure(code: .budget, status: status, requestID: requestID,
                             pausedUntil: Self.regainDate(in: text) ?? Self.firstOfNextMonth(after: now, calendar: calendar))
        }
        let code: AIErrorCode = switch kind {
        case .noSignal: .noSignal
        case .timeout: .timeout
        case .rateLimited: .busy
        case .attestFailed, .attestUnsupported: .attest
        case .missingCredential: .noDevKey
        case .refused, .cutOff, .unreadable: .badAnswer
        case .other:
            // Build choice: the 8 fixed codes have no row for other API errors. A server error waits like a busy
            // one; a refused credential is App Attest; a refused request cannot succeed as sent, so it counts as a
            // bad answer; anything with no status (a network fault) counts as no signal.
            switch status {
            case 429, 500, 529: .busy
            case 401, 403: .attest
            case 400, 404, 413: .badAnswer
            default: .noSignal
            }
        }
        // 429 and 529 both arrive as `rateLimited` with no status (DX11): never guess one.
        return AIFailure(code: code, status: kind == .rateLimited ? nil : status, requestID: requestID)
    }

    /// The package puts the request ID in its error text: "... (request_id: req_011CX...)".
    static func requestID(in text: String) -> String? {
        guard let range = text.range(of: #"req_[A-Za-z0-9]+"#, options: .regularExpression) else { return nil }
        return String(text[range])
    }

    /// The package's API errors start with the error type ("invalid_request_error: ..."); each type has one status.
    static func status(in text: String) -> Int? {
        let types: [(String, Int)] = [
            ("invalid_request_error", 400), ("authentication_error", 401), ("permission_error", 403),
            ("not_found_error", 404), ("request_too_large", 413), ("rate_limit_error", 429), ("api_error", 500),
            ("overloaded_error", 529),
        ]
        return types.first { text.hasPrefix($0.0) }?.1
    }

    static func isBudget(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.contains("credit balance") || lower.contains("usage limit") || lower.contains("spend limit")
    }

    /// "You will regain access on 2027-01-01 at 00:00 UTC."
    static func regainDate(in text: String) -> Date? {
        guard let range = text.range(of: #"regain access on \d{4}-\d{2}-\d{2}"#, options: .regularExpression) else {
            return nil
        }
        let day = text[range].suffix(10)
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "UTC")
        format.dateFormat = "yyyy-MM-dd"
        return format.date(from: String(day))
    }

    static func firstOfNextMonth(after now: Date, calendar: Calendar) -> Date {
        let start = calendar.dateInterval(of: .month, for: now)?.start ?? now
        return calendar.date(byAdding: .month, value: 1, to: start) ?? now
    }
}
