import EZFeedRules
import Foundation
import os

/// E13, E20: why a download gave no page.
enum DownloadProblem: Error, Equatable {
    /// E20: http, a local address, too many redirects, or a redirect to any of these.
    case refused
    /// E13: 404 or 410: "Page not found."
    case notFound
    /// Any other refusal by the site: "Site blocked the copy."
    case blocked
    /// E20: over 5 MB (page) or 15 MB (photo).
    case tooBig
    /// E13: not a web page: "No recipe on this page."
    case notHTML
    case noSignal
}

/// ENG-T13, E20: safe downloads only. https only; never a home-network address or the phone itself; at most 5
/// redirects, each checked; a page up to 5 MB and a photo up to 15 MB; 20 seconds. An ordinary page download, as
/// Safari makes (N10), with no cookies, so no account or personal detail goes with it.
final class Downloader: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private static let log = Logger(subsystem: "EZFeed", category: "recipe")
    /// N10: the request looks like Safari on an iPhone, nothing more.
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 27_1 like Mac OS X) AppleWebKit/605.1.15 "
        + "(KHTML, like Gecko) Version/27.0 Mobile/15E148 Safari/604.1"

    private let configuration: URLSessionConfiguration
    /// The redirect count and whether one was refused; the session's delegate calls arrive on its own queue.
    private let redirectState = OSAllocatedUnfairLock(initialState: (count: 0, refused: false))

    /// Tests pass a configuration with a stub protocol.
    init(configuration: URLSessionConfiguration? = nil) {
        let base = configuration ?? .ephemeral
        base.httpCookieStorage = nil
        base.httpShouldSetCookies = false
        base.urlCache = nil
        base.timeoutIntervalForRequest = SafeLink.seconds
        base.timeoutIntervalForResource = SafeLink.seconds
        self.configuration = base
    }

    static func page(_ url: URL, configuration: URLSessionConfiguration? = nil) async -> Result<String, DownloadProblem> {
        let result = await Downloader(configuration: configuration).fetch(url, limit: SafeLink.pageBytes, wantsHTML: true)
        return result.map { data, encoding in
            String(data: data, encoding: encoding) ?? String(decoding: data, as: UTF8.self)
        }
    }

    static func photo(_ url: URL, configuration: URLSessionConfiguration? = nil) async -> Result<Data, DownloadProblem> {
        await Downloader(configuration: configuration).fetch(url, limit: SafeLink.photoBytes, wantsHTML: false)
            .map(\.0)
    }

    private func fetch(_ url: URL, limit: Int, wantsHTML: Bool) async -> Result<(Data, String.Encoding), DownloadProblem> {
        if let refusal = SafeLink.refusal(url) {
            Self.log.error("recipe: download refused: \(refusal.rawValue, privacy: .public)")
            return .failure(.refused)
        }
        var request = URLRequest(url: url)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(wantsHTML ? "text/html,application/xhtml+xml" : "image/*", forHTTPHeaderField: "Accept")
        request.setValue("en-GB,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (bytes, response) = try await session.bytes(for: request)
            if refused { return .failure(.refused) }
            guard let http = response as? HTTPURLResponse else { return .failure(.blocked) }
            if http.statusCode == 404 || http.statusCode == 410 { return .failure(.notFound) }
            guard (200..<300).contains(http.statusCode) else {
                Self.log.error("recipe: download status \(http.statusCode, privacy: .public)")
                return .failure(.blocked)
            }
            if http.expectedContentLength > Int64(limit) { return .failure(.tooBig) }
            let type = (http.mimeType ?? "").lowercased()
            if wantsHTML, !type.isEmpty, !type.contains("html") { return .failure(.notHTML) }
            var data = Data()
            for try await byte in bytes {
                data.append(byte)
                if data.count > limit { return .failure(.tooBig) }
            }
            return .success((data, Self.encoding(http.textEncodingName)))
        } catch let error as URLError {
            if refused { return .failure(.refused) }
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff,
                 .timedOut, .cannotConnectToHost, .dnsLookupFailed:
                return .failure(.noSignal)
            case .cannotFindHost, .badURL, .unsupportedURL:
                return .failure(.notFound)
            default:
                return .failure(.blocked)
            }
        } catch {
            return .failure(refused ? .refused : .blocked)
        }
    }

    private var refused: Bool { redirectState.withLock { $0.refused } }

    private static func encoding(_ name: String?) -> String.Encoding {
        switch name?.lowercased() {
        case "iso-8859-1", "latin1": .isoLatin1
        case "windows-1252": .windowsCP1252
        default: .utf8
        }
    }

    // E20: each redirect is checked; the sixth is refused.
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        let allowed = redirectState.withLock { state in
            state.count += 1
            let safe = state.count <= SafeLink.redirects && request.url.map { SafeLink.refusal($0) == nil } == true
            if !safe { state.refused = true }
            return safe
        }
        guard allowed else {
            task.cancel()
            return nil
        }
        return request
    }
}
