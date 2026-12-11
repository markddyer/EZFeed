import EZFeedAI
import Foundation

/// Why a request to the hunt's service gave nothing.
enum HuntProblem: Error, Equatable {
    case noSignal
    /// 401 or 403: the key is wrong, expired or from another workspace.
    case badKey
    /// Anything else: the status, or 0 for an answer that cannot be read.
    case failed(Int)
}

/// N13 route 2: the four requests the phone makes to Anthropic's scheduled service. Each carries the key, and nothing
/// about the owner but the food rules and the links already seen (N10). `tools/hunt/hunt.py` made the service's side.
struct HuntService: Sendable {
    typealias Send = @Sendable (URLRequest) async throws -> (Data, Int)

    let deployment: String
    let key: String
    let send: Send

    /// Is the key right, and does it reach this hunt?
    func check() async throws { _ = try await request("deployments/\(deployment)") }

    func pause() async throws { _ = try await request("deployments/\(deployment)/pause", body: Data("{}".utf8)) }

    func unpause() async throws { _ = try await request("deployments/\(deployment)/unpause", body: Data("{}".utf8)) }

    func update(message: String) async throws {
        _ = try await request("deployments/\(deployment)", body: HuntWire.update(message: message))
    }

    func runs() async throws -> [HuntWire.Run] {
        let query = [URLQueryItem(name: "deployment_id", value: deployment), URLQueryItem(name: "limit", value: "20")]
        return try HuntWire.runs(try await request("deployment_runs", query: query)).orUnreadable()
    }

    func session(_ id: String) async throws -> HuntWire.Session {
        try HuntWire.session(try await request("sessions/\(id)")).orUnreadable()
    }

    func answer(_ id: String) async throws -> HuntAnswer {
        // Only the hunt's own answer: never the search results it read.
        let query = [URLQueryItem(name: "types[]", value: "agent.custom_tool_use"), URLQueryItem(name: "limit", value: "20")]
        return try HuntWire.answer(try await request("sessions/\(id)/events", query: query)).orUnreadable()
    }

    private func request(_ path: String, query: [URLQueryItem] = [], body: Data? = nil) async throws -> Data {
        var parts = URLComponents(string: "https://api.anthropic.com/v1/" + path)
        if !query.isEmpty { parts?.queryItems = query }
        guard let url = parts?.url else { throw HuntProblem.failed(0) }
        var request = URLRequest(url: url)
        request.httpMethod = body == nil ? "GET" : "POST"
        request.httpBody = body
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        request.setValue("managed-agents-2026-04-01", forHTTPHeaderField: "anthropic-beta")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        let data: Data, status: Int
        do {
            (data, status) = try await send(request)
        } catch {
            throw HuntProblem.noSignal
        }
        switch status {
        case 200..<300: return data
        case 401, 403: throw HuntProblem.badKey
        default: throw HuntProblem.failed(status)
        }
    }

    /// The network. No cookies, no cache, and no redirect is followed, so the key goes to api.anthropic.com only.
    static let live: Send = { request in
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    /// The hunt's ID, which is not a secret: `HUNT_DEPLOYMENT_ID` in Config/Local.xcconfig. Nil in a build without one.
    static var deployment: String? {
        let id = Bundle.main.object(forInfoDictionaryKey: "HuntDeploymentID") as? String ?? ""
        return id.hasPrefix("depl_") ? HuntWire.safeID(id) : nil
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}

private extension Optional {
    func orUnreadable() throws -> Wrapped {
        guard let self else { throw HuntProblem.failed(0) }
        return self
    }
}
