import EZFeedRules
import Foundation
import Testing
@testable import EZFeedAI

/// ENG-T18, N13: the hunt's message, its answer's checks, and the service's answers. Made-up recipes only; the JSON has
/// the shape of the real run of 10 December 2026.
struct HuntTests {
    func idea(_ link: String, _ name: String = "Made-up soup", _ reason: String = "One pot") -> HuntAnswer.Idea {
        .init(link: link, name: name, reason: reason)
    }

    func links(_ ideas: [HuntAnswer.Idea]) -> [String] { HuntCheck.ideas(in: HuntAnswer(ideas: ideas)).map(\.link) }

    // MARK: The message (N10)

    @Test func n10_theMessageHoldsTheFoodRulesAndTheLinksOnly() {
        let text = Hunt.message(likes: ["eggs", " greek \n yoghurt "], never: ["olives"], dislikes: ["aubergine"],
                                seen: ["https://www.nhs.uk/recipes/made-up"])
        #expect(text.contains("I like: eggs, greek yoghurt\n"))
        #expect(text.contains("Never: olives\n"))
        #expect(text.contains("Not keen on: aubergine\n"))
        #expect(text.hasSuffix("Do not offer them again:\nhttps://www.nhs.uk/recipes/made-up"))
        #expect(Hunt.message(likes: [], never: [], dislikes: [], seen: []).contains("Never: nothing given"))
    }

    @Test func n13_onlyTheNewestSeenLinksAreSent() {
        let seen = (1...250).map { "https://www.nhs.uk/recipes/\($0)" }
        let text = Hunt.message(likes: [], never: [], dislikes: [], seen: seen)
        #expect(!text.contains("/50\n") && text.contains("/51\n") && text.hasSuffix("/250"))
    }

    /// `tools/hunt/example-message.txt` is what the paid test sent: the same words as the app's.
    @Test func n13_theSetUpScriptsExampleIsTheAppsMessage() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let example = try String(contentsOf: root.appending(path: "tools/hunt/example-message.txt"), encoding: .utf8)
        #expect(example.trimmingCharacters(in: .newlines) == Hunt.message(
            likes: ["chicken", "eggs", "lentils"], never: ["mushrooms", "olives"], dislikes: ["aubergine"],
            seen: ["https://www.bbcgoodfood.com/recipes/chilli-con-carne-recipe"]))
    }

    // MARK: The answer's checks (E19, E20, E61)

    @Test func e20_onlyPagesOnTheHuntsSitesCount() {
        #expect(links([idea("https://www.nhs.uk/recipes/soup"), idea("https://www.waitrose.com/ecom/recipe/eggs")]).count == 2)
        for bad in ["https://evil.example.com/recipes/soup", "https://nhs.uk.evil.com/recipes/soup",
                    "https://notdiabetes.org.uk/recipes/soup", "https://www.nhs.uk/", "https://www.nhs.uk:8443/soup",
                    "javascript:alert(1)", "file:///etc/hosts", "", "soup"] {
            #expect(links([idea(bad)]).isEmpty, "\(bad)")
        }
    }

    @Test func e61_linksLoseTheirTrackingPartAndRepeatsGo() {
        #expect(links([idea("http://www.nhs.uk/recipes/soup/?utm=1#top"), idea("https://www.nhs.uk/recipes/soup")])
            == ["https://www.nhs.uk/recipes/soup"])
    }

    @Test func dr30_aNameOrReasonIsOneShortLine() {
        let found = HuntCheck.ideas(in: HuntAnswer(ideas: [
            idea("https://www.nhs.uk/a/b", "Made-up\nsoup\u{0}", "One pot, freezes well and then also keeps for ages."),
        ]))
        #expect(found.first?.name == "Made-up soup")
        #expect(found.first?.reason == "One pot, freezes well and then")
        #expect(links([idea("https://www.nhs.uk/a/b", "  ")]).isEmpty)
    }

    // MARK: The service's answers

    @Test func e17_readsTheRealShape() throws {
        let events = Data(#"""
        {"data":[{"type":"agent.custom_tool_use","name":"save_ideas","id":"sevt_1","input":{"ideas":[
          {"link":"https://www.nhs.uk/recipes/soup","name":"Made-up soup","reason":"One pot"},{"name":"No link"}]}}],
         "next_page":null}
        """#.utf8)
        let answer = try #require(HuntWire.answer(events))
        #expect(answer.ideas.count == 2)
        #expect(HuntCheck.ideas(in: answer).map(\.name) == ["Made-up soup"])
    }

    /// Owner, 11 December 2026: the main ingredients come too, because a traybake's name does not hold them all.
    @Test func n13_theMainIngredientsAreReadAndOldIdeasStillOpen() throws {
        let events = Data(#"""
        {"data":[{"name":"save_ideas","input":{"ideas":[
          {"link":"https://www.nhs.uk/a/b","name":"Made-up traybake","reason":"One tray","main":["lamb"," aubergine\n",""]},
          {"link":"https://www.nhs.uk/a/c","name":"Made-up soup","reason":"One pot","main":"oops"}]}}]}
        """#.utf8)
        let found = HuntCheck.ideas(in: try #require(HuntWire.answer(events)))
        #expect(found.map(\.main) == [["lamb", "aubergine"], []])
        #expect(found.first?.texts == ["Made-up traybake", "One tray", "lamb", "aubergine"])
        // An idea stored by an older build has no main ingredients.
        let old = Data(#"[{"link":"https://www.nhs.uk/a/b","name":"Made-up soup","reason":"One pot"}]"#.utf8)
        #expect(try JSONDecoder().decode([HuntIdea].self, from: old).first?.main == nil)
    }

    @Test func e17_aGarbledAnswerIsNotRead() {
        for bad in ["", "{", #"{"data":[]}"#, #"{"data":[{"name":"save_ideas","input":{"ideas":"none"}}]}"#,
                    #"{"data":[{"name":"save_ideas"}]}"#, #"{"data":[{"name":"other","input":{"ideas":[]}}]}"#] {
            #expect(HuntWire.answer(Data(bad.utf8)) == nil, "\(bad)")
        }
    }

    @Test func n11_theRunsCostComesFromTheService() throws {
        let body = Data(#"""
        {"status":"idle","usage":{"input_tokens":6,"output_tokens":1358,"cache_read_input_tokens":7149,
         "cache_creation":{"ephemeral_1h_input_tokens":0,"ephemeral_5m_input_tokens":18803},
         "list_cost":{"amount":"16","currency":"USD"}}}
        """#.utf8)
        let session = try #require(HuntWire.session(body))
        #expect(!session.working && session.dollars == 0.16 && session.tokensIn == 25_958 && session.tokensOut == 1_358)
        #expect(HuntWire.session(Data(#"{"status":"running"}"#.utf8))?.working == true)
        let entry = AIJobLogEntry(job: .hunt, model: "made-up", tokensIn: session.tokensIn,
                                  tokensOut: session.tokensOut, at: .now, dollars: session.dollars)
        #expect(entry.cost == 0.16)
    }

    @Test func n13_runsAreReadAndABadIDNeverReachesAnAddress() throws {
        let runs = try #require(HuntWire.runs(Data(#"""
        {"data":[{"id":"drun_1","created_at":"2026-12-13T16:02:26.018930Z","session_id":"sesn_1"},
                 {"id":"drun_2","created_at":"2026-12-06T16:01:00Z","session_id":null},
                 {"id":"drun_3","created_at":"2026-12-06T16:01:00Z","session_id":"../keys"}]}
        """#.utf8)))
        #expect(runs.map(\.session) == ["sesn_1", nil, nil])
        #expect(runs[0].startedAt == ISO8601DateFormatter().date(from: "2026-12-13T16:02:26Z"))
    }

    @Test func n13_anOldLogLineWithoutACostStillReads() throws {
        let line = #"{"job":"typedMeal","model":"made-up","tokensIn":1000,"tokensOut":100,"at":0,"tryNumber":0,"tryLimit":0}"#
        #expect(try JSONDecoder().decode(AIJobLogEntry.self, from: Data(line.utf8)).dollars == nil)
    }

    // MARK: The page's own ingredients

    @Test func n13_thePagesIngredientsGoWithTheIdea() throws {
        let idea = HuntIdea(link: "https://www.nhs.uk/recipes/a", name: "Made-up traybake", reason: "One tray")
        let html = #"""
        <title>Made-up traybake</title><script type="application/ld+json">[{"@type":"Recipe","name":"Made-up sauce",
        "recipeIngredient":["1 lemon"]},{"@type":"Recipe","name":"Made-up traybake","recipeYield":"Serves 4",
        "recipeIngredient":["400 g lamb","  2 aubergines\n","",""]}]</script>
        """#
        let read = try #require(idea.reading(html: html))
        #expect(read.ingredients == ["400 g lamb", "2 aubergines"] && read.servings == 4)
        #expect(read.name == idea.name && read.link == idea.link)
        // Kept with the record and read back; an idea saved before this has none.
        #expect(try JSONDecoder().decode(HuntIdea.self, from: JSONEncoder().encode(read)) == read)
        let old = #"{"link":"https://www.nhs.uk/recipes/a","name":"Made-up traybake","reason":"One tray"}"#
        #expect(try JSONDecoder().decode(HuntIdea.self, from: Data(old.utf8)) == idea)
    }

    @Test(arguments: ["", "<html>Sign in to the hotel</html>",
                      #"<script type="application/ld+json">{"@type":"Recipe","name":"Made-up"}</script>"#])
    func e5_aPageWithNoIngredientsIsNotRead(html: String) {
        #expect(HuntIdea(link: "https://www.nhs.uk/recipes/a", name: "Made-up", reason: "").reading(html: html) == nil)
    }

    // MARK: Sunday (N13)

    @Test func n13_theNewestSundayIsReadyTenMinutesAfterFour() throws {
        let read = ISO8601DateFormatter()
        func newest(_ now: String) -> Date { HuntWeek.newest(now: read.date(from: now)!) }
        let thirteenth = read.date(from: "2026-12-13T16:00:00Z"), sixth = read.date(from: "2026-12-06T16:00:00Z")
        #expect(newest("2026-12-13T16:09:59Z") == sixth)
        #expect(newest("2026-12-13T16:10:00Z") == thirteenth)
        #expect(newest("2026-12-19T09:00:00Z") == thirteenth)
        // Summer time: 16:00 in London is 15:00 UTC.
        #expect(newest("2026-07-06T09:00:00Z") == read.date(from: "2026-07-05T15:00:00Z"))
    }
}
