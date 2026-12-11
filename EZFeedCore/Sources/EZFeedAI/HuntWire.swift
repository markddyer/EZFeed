import Foundation

/// The weekly hunt's few answers from Anthropic's scheduled service (Claude Managed Agents, beta
/// `managed-agents-2026-04-01`), read without a library: `ClaudeForFoundationModels` does not cover this service.
/// Only the fields the app uses.
public enum HuntWire {
    /// One weekly run. No session: it never started.
    public struct Run: Sendable, Equatable {
        public var id: String
        public var startedAt: Date
        public var session: String?

        public init(id: String, startedAt: Date, session: String?) {
            self.id = id
            self.startedAt = startedAt
            self.session = session
        }
    }

    public struct Session: Sendable, Equatable {
        public var working: Bool
        /// What the run cost, from the service itself (searches included).
        public var dollars: Double
        public var tokensIn: Int
        public var tokensOut: Int
    }

    /// `GET /v1/deployment_runs?deployment_id=…`
    public static func runs(_ data: Data) -> [Run]? {
        struct Page: Decodable {
            struct Item: Decodable { var id: String; var created_at: String; var session_id: String? }
            var data: [Item]
        }
        guard let page = try? JSONDecoder().decode(Page.self, from: data) else { return nil }
        return page.data.compactMap { item in
            date(item.created_at).map { Run(id: item.id, startedAt: $0, session: item.session_id.flatMap(safeID)) }
        }
    }

    /// `GET /v1/sessions/{id}`
    public static func session(_ data: Data) -> Session? {
        struct Body: Decodable {
            struct Usage: Decodable {
                struct Money: Decodable { var amount: String }
                struct Written: Decodable { var ephemeral_5m_input_tokens: Int?; var ephemeral_1h_input_tokens: Int? }
                var input_tokens: Int?
                var output_tokens: Int?
                var cache_read_input_tokens: Int?
                var cache_creation: Written?
                var list_cost: Money?
            }
            var status: String
            var usage: Usage?
        }
        guard let body = try? JSONDecoder().decode(Body.self, from: data) else { return nil }
        let usage = body.usage
        let cached = (usage?.cache_creation?.ephemeral_5m_input_tokens ?? 0)
            + (usage?.cache_creation?.ephemeral_1h_input_tokens ?? 0) + (usage?.cache_read_input_tokens ?? 0)
        return Session(working: body.status != "idle" && body.status != "terminated",
                       dollars: (Double(usage?.list_cost?.amount ?? "") ?? 0) / 100,
                       tokensIn: (usage?.input_tokens ?? 0) + cached, tokensOut: usage?.output_tokens ?? 0)
    }

    /// `GET /v1/sessions/{id}/events?types[]=agent.custom_tool_use`: the newest readable `save_ideas` input.
    public static func answer(_ data: Data) -> HuntAnswer? {
        struct Page: Decodable {
            struct Event: Decodable {
                var name: String?
                var input: HuntAnswer?

                enum CodingKeys: String, CodingKey { case name, input }

                init(from decoder: any Decoder) throws {
                    let parts = try decoder.container(keyedBy: CodingKeys.self)
                    name = try? parts.decode(String.self, forKey: .name)
                    input = try? parts.decode(HuntAnswer.self, forKey: .input)
                }
            }
            var data: [Event]
        }
        guard let page = try? JSONDecoder().decode(Page.self, from: data) else { return nil }
        return page.data.last { $0.name == Hunt.answerTool && $0.input != nil }?.input
    }

    /// `POST /v1/deployments/{id}`: what the next run starts with.
    public static func update(message: String) -> Data {
        struct Body: Encodable {
            struct Event: Encodable {
                struct Block: Encodable { var type = "text"; var text: String }
                var type = "user.message"
                var content: [Block]
            }
            var initial_events: [Event]
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(Body(initial_events: [.init(content: [.init(text: message)])]))) ?? Data()
    }

    /// An ID goes into an address, so it may hold only letters, digits, "_" and "-".
    public static func safeID(_ id: String) -> String? {
        let ok = !id.isEmpty && id.count <= 100
            && id.unicodeScalars.allSatisfy { $0.isASCII && ($0.properties.isAlphabetic || ("0"..."9").contains($0)
                                                            || $0 == "_" || $0 == "-") }
        return ok ? id : nil
    }

    /// "2026-12-10T21:40:26.018930Z", with or without the part of a second.
    static func date(_ text: String) -> Date? {
        let whole = text.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        return ISO8601DateFormatter().date(from: whole)
    }
}

/// N13, E17: which Sunday's hunt to read, and when to stop trying.
public enum HuntWeek {
    /// `tools/hunt/hunt.py` runs it every Sunday at 16:00 UK time, up to 9 minutes late.
    public static let hour = 16
    static let ready: TimeInterval = 10 * 60
    /// E17: the first read, then the next 3 app opens.
    public static let tries = 4
    /// A run takes under a minute; one still working after this long has not worked.
    public static let longest: TimeInterval = 60 * 60

    /// The newest Sunday 16:00 whose ideas should be ready now.
    public static func newest(now: Date) -> Date {
        var london = Calendar(identifier: .gregorian)
        london.timeZone = TimeZone(identifier: "Europe/London") ?? .gmt
        return london.nextDate(after: now.addingTimeInterval(1 - ready),
                               matching: DateComponents(hour: hour, minute: 0, second: 0, weekday: 1),
                               matchingPolicy: .nextTime, direction: .backward) ?? .distantPast
    }
}
