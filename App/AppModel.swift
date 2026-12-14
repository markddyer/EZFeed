import EZFeedRules
import Foundation
import Observation
import os
import SwiftData

/// The app's state for every screen: the store, the food table, Health readings and what the rules work out from
/// them. The rules themselves live in `EZFeedRules`; this class only gathers their inputs.
@Observable @MainActor
final class AppModel {
    enum StoreState { case loading, open, failed }

    /// DR-7: "Logged: Greek yoghurt 150 g · Undo · Change amount", shown for 5 seconds. DR-13: a swipe delete shows
    /// the same bar with Undo.
    struct Banner: Equatable {
        enum Undo: Equatable {
            /// Undo a log: delete these entries. A typed meal that had waited (N12) goes back to waiting.
            case unlog([UUID], meal: TypedMealCopy? = nil)
            /// Undo a typed meal's delete.
            case retype(TypedMealCopy)
            /// Undo a delete: put these entries back.
            case restore([LogEntry], via: [String])
            /// Undo "Cooked it" (E1): the batch goes and the row is as it was.
            case uncook(UUID, PlanRow)
        }

        let text: String
        /// nil: a message only.
        let undo: Undo?
        /// "Change amount" shows after one item was logged.
        let changeID: UUID?
    }

    let launch: AppLaunch
    let calendar: Calendar
    private(set) var storeState: StoreState = .loading
    private(set) var table: CoFIDTable?
    private(set) var standIns: StandIns?
    private(set) var health = HealthSnapshot.none
    /// Set when this open's first Health read has finished, was not needed, or took over 3 s.
    private(set) var healthChecked = false
    private(set) var profile: ProfileRecord?
    /// The last 21 food days of entries: enough for the 7-day limits window and Recent.
    private(set) var entries: [LogEntry] = []
    private(set) var myFoods: [FoodRecord] = []
    /// Part 6: copied recipes, newest first.
    private(set) var recipes: [RecipeRecord] = []
    // Build step 5 (App/Week/): the stored plans and cooked batches, and the plan's state while the app runs.
    var plans: [PlanRecord] = []
    var batches: [BatchRecord] = []
    var plan = PlanState()
    /// The loaded log entries' IDs, so a plan row knows whether its entry still exists.
    private(set) var entryIDs: Set<UUID> = []
    /// The log entries that ate a batch portion, however old.
    var batchEntryIDs: Set<UUID> = []
    /// N12: typed meals not logged yet, oldest first (App/Meals/TypedMeals.swift).
    private(set) var waitingMeals: [MealRecord] = []
    // Build step 7 (App/Hunt/): each weekly hunt's ideas, newest first, and the hunt's key, service and memory.
    private(set) var huntRecords: [HuntRecord] = []
    var hunt: HuntState
    /// E4: the read under way for each waiting meal, and its own job ID.
    var mealReads: [UUID: UUID] = [:]
    /// E14: pages shared from Safari that could not be copied, shown in Recipes until dismissed (this open only).
    var copyNotes: [CopyNote] = [] {
        didSet { if !launch.isSample { Self.saveCopyNotes(copyNotes) } }
    }
    var banner: Banner?
    /// When the app last came to the front, to time one-tap logs (ENG-T21).
    var activeSince: Date?
    /// ENG-T21: the median seconds per log, from every timed log since the first day of use.
    private(set) var medianLogSeconds: Double?
    /// DR-10: iCloud signed out: "Backup off: this phone only."
    private(set) var backupOff = false

    /// Kept for the app's life: a context does not keep its container, and a dropped container crashes the next read.
    @ObservationIgnored private var container: ModelContainer?
    @ObservationIgnored private(set) var context: ModelContext?
    @ObservationIgnored private var bannerTask: Task<Void, Never>?
    @ObservationIgnored private var startTask: Task<Void, Never>?
    @ObservationIgnored private let healthReader = HealthReader()
    /// ENG-T10: the only way to Claude. Sample mode has none, so it never calls AI.
    @ObservationIgnored let gateway: AIGateway
    /// Packets being read or matched now, so a second tap waits for the first (E4).
    @ObservationIgnored var busyBarcodes: Set<String> = []
    /// DR-24, E54: the plan's work after a change, one at a time.
    @ObservationIgnored var planTask: Task<Void, Never>?
    /// The week's plan being made, so "Cook today" can wait for it.
    @ObservationIgnored var weekTask: Task<Void, Never>?
    /// E14: one pass over the shared pages at a time (an open and returning signal can both start one).
    @ObservationIgnored var importingShared = false
    @ObservationIgnored var sharedWatch: SharedFolderWatch?
    /// N12: waiting AI jobs try again when signal returns.
    @ObservationIgnored private let signal = SignalWatch()

    init(launch: AppLaunch, calendar: Calendar = .current, transport: (any AITransport)? = nil,
         hunt: HuntState? = nil) {
        self.launch = launch
        self.calendar = calendar
        self.hunt = hunt ?? Self.hunt(for: launch)
        gateway = AIGateway(transport: transport ?? Self.transport(for: launch),
                            log: AIJobLog(file: launch.isSample ? nil : AIJobLog.standard), calendar: calendar)
    }

    /// Sample mode never calls AI; EZFeedDev's `-aiRecorded` mode answers from recorded answers instead.
    static func transport(for launch: AppLaunch) -> (any AITransport)? {
        #if EZFEED_DEV
        if RecordedAI.isOn { return RecordedTransport() }
        #endif
        return launch.isSample ? nil : ClaudeTransport.current()
    }

    /// Sample mode has a made-up hunt; it never uses the key or the network.
    static func hunt(for launch: AppLaunch) -> HuntState {
        #if EZFEED_DEV
        if launch.isSample { return RecordedHunt.state(for: launch) }
        #endif
        return .live()
    }

    /// Sample mode runs at the `-clock` time; the real app at the real time.
    var now: Date { launch.clock ?? Date() }
    var today: FoodDay { FoodDay(containing: now, calendar: calendar) }

    // MARK: Start

    /// Runs once; a second caller (a reminder's button at launch) waits for the first.
    func start() async {
        if let startTask { return await startTask.value }
        let task = Task { await open() }
        startTask = task
        await task.value
    }

    private func open() async {
        guard storeState == .loading else { return }
        // E46: load the food table once, off the screen's work.
        let started = Date()
        let loaded = await Task.detached(priority: .userInitiated) { try? CoFIDTable.bundled() }.value
        table = loaded
        standIns = loaded.map(StandIns.init)
        DevLog.event(.cofidLoaded, [.ms: Int(Date().timeIntervalSince(started) * 1000),
                                    .foods: loaded?.foods.count ?? 0])

        if launch.isSample {
            guard let container = try? StoreOpen.inMemory() else { storeState = .failed; return }
            self.container = container
            context = container.mainContext
            #if EZFEED_DEV
            if let sample = launch.sample, let table = loaded {
                SampleStore.fill(container.mainContext, with: sample, table: table, now: now, calendar: calendar)
                if launch.screen == .aiUse {
                    for entry in SampleStore.aiLog(now: now, calendar: calendar) { gateway.log.append(entry) }
                }
                if sample == .week {
                    for recipe in SampleStore.recipes(table: table, now: now) { container.mainContext.insert(recipe) }
                    container.mainContext.insert(RecordedHunt.record(now: now))
                    try? container.mainContext.save()
                }
            }
            #endif
        } else {
            switch StoreOpen.open(at: StoreOpen.defaultURL()) {
            case .opened(let container):
                self.container = container
                context = container.mainContext
                DevLog.event(.storeOpened)
            case .failed:
                storeState = .failed
                return
            }
        }
        storeState = .open
        if !launch.isSample {
            signal.start { [weak self] in Task { await self?.catchUpAI() } }
            copyNotes = Self.loadCopyNotes()
            sharedWatch = SharedPage.folder().flatMap { folder in
                SharedFolderWatch(folder) { [weak self] in Task { await self?.importSharedPages() } }
            }
        }
        backupOff = Self.backupOff(isSample: launch.isSample,
                                   hasICloudAccount: FileManager.default.ubiquityIdentityToken != nil)
        reload()
        #if EZFEED_DEV
        // The made-up recipes join the library as the app would add them.
        if launch.isSample, recipes.contains(where: { savedFood(for: $0.ref) == nil }) {
            for recipe in recipes { syncRecipeFood(recipe) }
            save()
            reload()
        }
        #endif
        refreshPacketFigures()
        // CEO-6: never a blank screen if Health is slow: after 3 s the app goes on without it.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            self?.healthChecked = true
        }
        await readHealthIfReady()
    }

    /// DR-10: "Backup off: this phone only." when no iCloud account is signed in (never in sample mode).
    nonisolated static func backupOff(isSample: Bool, hasICloudAccount: Bool) -> Bool {
        !isSample && !hasICloudAccount
    }

    /// DX-T5: try the store again after "Can't open your data." Nothing is deleted or reset (DX15).
    func retryStore() async {
        guard storeState == .failed else { return }
        storeState = .loading
        startTask = nil
        await start()
    }

    /// CEO-6: Health is read each time the app opens, once the first run's own answers are saved (the first-run
    /// screen asks for Health itself). Owner, 9 Dec 2026: the details were asked again after every fresh start,
    /// because height and weight from Health are held in memory only (N10) and the old check ("profile complete?")
    /// ran before Health was read, so Health was never read.
    func readHealthIfReady() async {
        defer { healthChecked = true }
        guard Self.readsHealthAtOpen(isSample: launch.isSample, birthYear: profile?.birthYear ?? 0,
                                     sex: profile?.sex ?? "") else { return }
        await readHealth()
    }

    /// True once the first run's own answers (birth date and sex) are saved; height and weight may come only from
    /// Health, so they cannot decide this.
    nonisolated static func readsHealthAtOpen(isSample: Bool, birthYear: Int, sex: String) -> Bool {
        !isSample && birthYear > 0 && !sex.isEmpty
    }

    func readHealth() async {
        guard HealthReader.isAvailable else { return }
        _ = await healthReader.requestAccess()
        health = await healthReader.read(now: now, calendar: calendar)
        DevLog.event(.healthRead, [.days: health.days.count])
    }

    func reload() {
        guard let context else { return }
        let profiles = (try? context.fetch(FetchDescriptor<ProfileRecord>(
            sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        if let first = profiles.first {
            profile = first
        } else {
            let fresh = ProfileRecord()
            fresh.startedOn = today.description
            context.insert(fresh)
            profile = fresh
            save()
        }
        let since = today.adding(days: -21, calendar: calendar).description
        let records = (try? context.fetch(FetchDescriptor<LogRecord>(
            predicate: #Predicate { $0.foodDay >= since },
            // Items of one typed meal share their time, so they keep the order they were logged in.
            sortBy: [SortDescriptor(\.eatenAt), SortDescriptor(\.loggedAt)]))) ?? []
        entries = records.map(\.entry)
        entryIDs = Set(entries.map(\.id))
        myFoods = (try? context.fetch(FetchDescriptor<FoodRecord>(sortBy: [SortDescriptor(\.name)]))) ?? []
        recipes = (try? context.fetch(FetchDescriptor<RecipeRecord>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))) ?? []
        waitingMeals = (try? context.fetch(FetchDescriptor<MealRecord>(sortBy: [SortDescriptor(\.eatenAt)]))) ?? []
        // Two phones can both keep one run: it counts once.
        huntRecords = ((try? context.fetch(FetchDescriptor<HuntRecord>(
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]))) ?? [])
            .reduce(into: []) { kept, record in
                if !kept.contains(where: { $0.runID == record.runID }) { kept.append(record) }
            }
        var timed = FetchDescriptor<LogRecord>(predicate: #Predicate { $0.logSeconds >= 0 })
        timed.propertiesToFetch = [\.logSeconds]
        medianLogSeconds = UseCheck.median(((try? context.fetch(timed)) ?? []).map(\.logSeconds))
        reloadPlan()
        MealReminders.schedule(self)
    }

    private func save() {
        do {
            try context?.save()
        } catch {
            Logger(subsystem: "com.tracker.ezfeed", category: "store").error("STORE_SAVE_FAILED")
        }
    }

    // MARK: Profile and targets

    var ageYears: Int? {
        guard let profile, profile.birthYear > 0 else { return nil }
        let parts = calendar.dateComponents([.year, .month], from: now)
        var age = (parts.year ?? 0) - profile.birthYear
        if (parts.month ?? 1) < max(1, profile.birthMonth) { age -= 1 }
        return age
    }

    var weightFromHealth: Bool { health.weightKg != nil }
    var heightFromHealth: Bool { health.heightCm != nil }

    /// The rules' profile, or nil until the first-run profile is complete.
    var ruleProfile: Profile? {
        guard let profile, let age = ageYears, let sex = Sex(rawValue: profile.sex) else { return nil }
        let height = health.heightCm ?? (profile.typedHeightCm > 0 ? profile.typedHeightCm : nil)
        let weight = health.weightKg ?? (profile.typedWeightKg > 0 ? profile.typedWeightKg : nil)
        guard let height, let weight else { return nil }
        return Profile(ageYears: age, sex: sex, heightCm: height, weightKg: weight,
                       activity: ActivityLevel(rawValue: profile.activity) ?? .typical,
                       goal: Goal(rawValue: profile.goal) ?? .eatBetter,
                       pregnant: sex == .female && profile.pregnant,
                       breastfeeding: sex == .female && profile.breastfeeding)
    }

    /// The first-run screen shows only after this open's Health read (or 3 s), so a profile whose height and weight
    /// come from Health is never asked for again.
    var needsProfile: Bool { storeState == .open && healthChecked && ruleProfile == nil }

    var need: EnergyNeed? {
        ruleProfile.map { EnergyNeedCalculator.need($0, healthDays: health.days, now: now, calendar: calendar) }
    }

    var targetsResult: TargetsResult? {
        guard let ruleProfile, let need else { return nil }
        return Targets.make(ruleProfile, need: need)
    }

    var targets: DayTargets? {
        if case .targets(let targets) = targetsResult { return targets }
        return nil
    }

    var targetsOff: TargetsOff? {
        if case .totalsOnly(let reason) = targetsResult { return reason }
        return nil
    }

    var needsWeight: Bool {
        guard let profile else { return false }
        let last = [health.weightAt, profile.typedWeightAt].compactMap { $0 }.max()
        return WeightCheck.needsWeight(lastReading: last, goal: Goal(rawValue: profile.goal) ?? .eatBetter, now: now)
    }

    /// CEO-6: a typed weight, used when Health has none.
    func setTypedWeight(_ kilograms: Double) {
        editProfile {
            $0.typedWeightKg = kilograms
            $0.typedWeightAt = now
        }
    }

    /// Every change to the profile goes through here, so it is saved at once.
    func editProfile(_ change: (ProfileRecord) -> Void) {
        guard let profile else { return }
        let before = targets
        let goal = profile.goal
        change(profile)
        save()
        reload()
        // DR-24: a new goal plans the rest of today again. E54: other new targets only check the rows.
        if targets != before { planChanged(.init(mustReplan: profile.goal != goal, mustRecheck: true)) }
    }

    /// E27: "Expires 3 March: update in TestFlight." from day 80.
    var expiryLine: String? { ExpiryLine.line(buildDate: ExpiryLine.buildDate, now: now, calendar: calendar) }

    // MARK: Today

    var todayEntries: [LogEntry] { entries.filter { $0.foodDay == today }.sorted { $0.eatenAt < $1.eatenAt } }

    var todayTotals: DayTotals { eatenTotals(today) }

    /// What was eaten on a food day (DR-40: Today also shows the 6 days before).
    func eatenTotals(_ day: FoodDay) -> DayTotals { DayTotals(day: day, entries: entries, standIns: standIns) }

    /// DR-40 (R18): a past day's rings, what was low over the whole day, and its warnings. Today's own for today.
    func status(on day: FoodDay) -> TodayStatus? {
        guard day != today else { return status }
        if let targets {
            let check = LimitCheck(targets: targets, standIns: standIns, today: day, entries: entries,
                                   calendar: calendar)
            return TodayStatus.make(targets: targets, limits: check, shareGone: 1)
        }
        return targetsOff == nil ? nil : TodayStatus.totalsOnly(eatenTotals(day))
    }

    /// The numbers line, "Low today" and the warnings (DR-9, DR-26, DR-27); nil until the profile is complete.
    var status: TodayStatus? {
        if let targets {
            let check = LimitCheck(targets: targets, standIns: standIns, today: today, entries: entries,
                                   calendar: calendar)
            return TodayStatus.make(targets: targets, limits: check,
                                    shareGone: eatingWindow.shareGone(at: now, calendar: calendar))
        }
        return targetsOff == nil ? nil : TodayStatus.totalsOnly(todayTotals)
    }

    func entries(on day: FoodDay) -> [LogEntry] {
        entries.filter { $0.foodDay == day }.sorted { $0.eatenAt < $1.eatenAt }
    }

    /// N16: the Week line's oily fish portions (today and the 6 food days before), aim and limit; nil when the
    /// targets are off (CEO-3).
    var oilyFishWeek: (portions: Int, aim: Int, limit: Int)? {
        guard let targets else { return nil }
        let check = LimitCheck(targets: targets, standIns: standIns, today: today, entries: entries, calendar: calendar)
        return (check.oilyFishPortions, targets.limits.oilyFishAimPerWeek, targets.limits.oilyFishPerWeek)
    }

    var mealTimes: MealTimes {
        var times = MealTimes()
        if let profile {
            times.breakfastEnds = profile.breakfastEnds
            times.lunchEnds = profile.lunchEnds
            times.eveningMealEnds = profile.eveningMealEnds
        }
        return times
    }

    var eatingWindow: EatingWindow {
        var window = EatingWindow()
        if let profile {
            window.firstMeal = profile.firstMealMinute
            window.lastMeal = profile.lastMealMinute
        }
        return window
    }

    var neverList: NeverList { NeverList(profile?.neverWords ?? []) }
    var dislikeList: DislikeList { DislikeList(profile?.dislikedWords ?? []) }

    var recent: [LogEntry] { namedNow(LogQueries.recent(entries, now: now, calendar: calendar), \.food, \.name) }

    /// The meal time now, for "Same as yesterday's [meal]"; after the evening meal, the evening meal.
    var currentMeal: MealTime {
        mealTimes.meal(at: now, calendar: calendar) ?? .eveningMeal
    }

    var sameAsYesterday: [LogEntry] {
        LogQueries.sameAsYesterday(currentMeal, entries: entries, today: today, mealTimes: mealTimes,
                                   calendar: calendar)
    }

    /// DR-11: the card asks for foods until the library holds 10 of the owner's own foods.
    static let ownFoodsForIdeas = 10

    var card: NowCard {
        guard targets != nil else { return NowCard(state: .off, mealsNotRead: mealsNotRead) }
        guard myFoods.count >= Self.ownFoodsForIdeas else {
            return NowCard(state: .addFoods, mealsNotRead: mealsNotRead)
        }
        let onPlan = Set(upcoming.filter { $0.day == today }.map(\.food)).union(gotFoods)
        let ready = Set(stock.filter { !$0.ready(at: now).isEmpty }.map(\.recipe))
        // N2, N12, E29: a recipe joins the ideas only once it is checked and complete.
        let unusable = Set(recipes.filter { !isUsable($0) }.map { $0.id.uuidString })
        let candidates = myFoods.filter { !($0.refKind == "recipe" && unusable.contains($0.refValue)) }.map { record in
            let food = record.food
            // N7: a batch portion that must be eaten soon (N6), today's plan, and "Already got it" (N14) score higher.
            return NowCandidate(food: food, grams: record.portionGrams > 0 ? record.portionGrams : 100,
                                liked: record.liked, lazyScore: lazyScore(of: record), mustEatSoon: ready.contains(food.id),
                                onPlanOrGot: onPlan.contains(food.id))
        }
        return nowCard(candidates)
    }

    /// N18: a recipe's food takes its recipe's score (ingredients, freezing and servings count there).
    func lazyScore(of record: FoodRecord) -> Double {
        guard record.refKind == "recipe", let recipe = recipes.first(where: { $0.id.uuidString == record.refValue })
        else { return record.lazyScore }
        return recipe.lazyScore
    }

    /// N7 over any foods: the owner's library (the card), or what a fridge photo shows (Part 7).
    func nowCard(_ candidates: [NowCandidate]) -> NowCard {
        guard let targets else { return NowCard(state: .off, mealsNotRead: mealsNotRead) }
        let check = LimitCheck(targets: targets, standIns: standIns, today: today, entries: entries,
                               calendar: calendar)
        let dayAgo = now.addingTimeInterval(-86_400)
        return NowCard.make(targets: targets, limits: check, candidates: candidates, never: neverList,
                            eatenInLastDay: Set(entries.filter { $0.eatenAt >= dayAgo }.map(\.food)),
                            mealsNotRead: mealsNotRead, window: eatingWindow, now: now, calendar: calendar)
    }

    /// CEO-11: "Logged days: 9 of 10", from the first day of use to yesterday (today is not over).
    var loggedDays: (count: Int, of: Int) {
        guard let profile, let first = FoodDay(string: profile.startedOn), first < today else { return (0, 0) }
        var days: [FoodDay] = []
        var day = max(first, today.adding(days: -14, calendar: calendar))
        while day < today {
            days.append(day)
            day = day.adding(days: 1, calendar: calendar)
        }
        return (LogQueries.loggedDays(days, entries: entries), days.count)
    }

    // MARK: Logging (one writer, E2)

    @discardableResult
    func log(_ food: Food, grams: Double, at time: Date? = nil, via: String, seconds: Double? = nil,
             row: PlanRow? = nil) -> LogEntry {
        let entry = LogWriter.entry(for: food, grams: grams, eatenAt: time ?? now, calendar: calendar)
        let timed = seconds ?? UseCheck.oneTapSeconds(activeSince: activeSince, now: Date())
        context?.insert(LogRecord(entry, via: via, logSeconds: timed))
        // Build choice (D94): a food logged for the first time joins My foods, with this amount as its usual portion,
        // so the library fills through daily use.
        if savedFood(for: food.id) == nil {
            var copy = food
            copy.portionGrams = grams
            context?.insert(FoodRecord(copy))
        }
        save()
        reload()
        showBanner(Banner(text: "Logged: \(Words.short(entry.name)) \(amount(entry.grams, of: entry.food))", undo: .unlog([entry.id]),
                          changeID: entry.id))
        planLogged([entry], rows: row.map { [$0] } ?? [])
        DevLog.event(.logged)
        return entry
    }

    /// "Same as yesterday's [meal]" logs that meal's items again, now.
    func logAgain(_ items: [LogEntry], via: String, at time: Date? = nil) {
        guard !items.isEmpty else { return }
        // A new log has the food's name as it is now; the old entry keeps its own (E2).
        let items = namedNow(items, \.food, \.name)
        let eatenAt = time ?? now
        let day = FoodDay(containing: eatenAt, calendar: calendar)
        var ids: [UUID] = []
        var new: [LogEntry] = []
        let timed = UseCheck.oneTapSeconds(activeSince: activeSince, now: Date())
        for item in items {
            let entry = LogEntry(id: UUID(), eatenAt: eatenAt, foodDay: day, name: item.name, grams: item.grams,
                                 nutrients: item.nutrients, food: item.food, group: item.group, kind: item.kind,
                                 ingredientsKnown: item.ingredientsKnown)
            context?.insert(LogRecord(entry, via: via, logSeconds: ids.isEmpty ? timed : nil))
            ids.append(entry.id)
            new.append(entry)
        }
        save()
        reload()
        let text = items.count == 1 ? "Logged: \(Words.short(items[0].name))" : "Logged: \(items.count) items"
        showBanner(Banner(text: text, undo: .unlog(ids), changeID: items.count == 1 ? ids.first : nil))
        planLogged(new)
    }

    /// DR-12: the reminder's "Same as yesterday's lunch", tapped with the app closed. Nothing is logged if that meal
    /// was logged since.
    func logSameAsBefore(_ meal: MealTime, at time: Date) {
        let day = FoodDay(containing: time, calendar: calendar)
        // A typed meal not logged yet (N12) counts too, or the meal would be logged twice.
        let alreadyLogged = (entries(on: day).map(\.eatenAt) + waitingMeals(on: day).map(\.eatenAt))
            .contains { mealTimes.meal(at: $0, calendar: calendar) == meal }
        guard !alreadyLogged else { return }
        let items = LogQueries.sameAsYesterday(meal, entries: entries, today: day, mealTimes: mealTimes,
                                               calendar: calendar)
        logAgain(items, via: "reminder", at: time)
    }

    func update(_ entry: LogEntry) {
        guard let record = record(entry.id) else { return }
        let before = record.entry
        record.update(from: entry)
        save()
        reload()
        planEntriesChanged([before, entry])
    }

    func delete(_ id: UUID) {
        guard let record = record(id) else { return }
        let entry = record.entry
        context?.delete(record)
        save()
        reload()
        planEntriesChanged([entry])
    }

    /// DR-13: a swipe delete, with the 5-second Undo bar.
    func deleteWithUndo(_ id: UUID) {
        guard let record = record(id) else { return }
        let entry = record.entry
        let via = record.via
        context?.delete(record)
        save()
        reload()
        showBanner(Banner(text: "Deleted: \(Words.short(entry.name))", undo: .restore([entry], via: [via]), changeID: nil))
        planEntriesChanged([entry])
    }

    /// The bar's Undo; nil for a message only.
    var bannerUndo: (() -> Void)? {
        guard banner?.undo != nil else { return nil }
        return { [weak self] in self?.undoBanner() }
    }

    func undoBanner() {
        guard let banner else { return }
        self.banner = nil
        var changed: [LogEntry] = []
        switch banner.undo {
        case .unlog(let ids, let meal):
            for id in ids {
                guard let record = record(id) else { continue }
                changed.append(record.entry)
                context?.delete(record)
            }
            if let meal { context?.insert(MealRecord(meal)) }
        case .retype(let meal):
            context?.insert(MealRecord(meal))
        case .restore(let entries, let via):
            changed = entries
            for (entry, via) in zip(entries, via) { context?.insert(LogRecord(entry, via: via)) }
        case .uncook(let batch, let row):
            return undoCooked(batch, row: row)
        case nil:
            return
        }
        save()
        reload()
        planEntriesChanged(changed)
    }

    func entry(_ id: UUID) -> LogEntry? { entries.first { $0.id == id } ?? record(id)?.entry }

    private func record(_ id: UUID) -> LogRecord? {
        try? context?.fetch(FetchDescriptor<LogRecord>(predicate: #Predicate { $0.id == id })).first
    }

    func showBanner(_ new: Banner) {
        banner = new
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.banner = nil
        }
    }

    // MARK: My foods

    /// "My foods" in Me: everything but recipes, which have their own list (DR-4).
    var ownFoods: [FoodRecord] { myFoods.filter { $0.refKind != "recipe" } }

    func savedFood(for ref: FoodRef) -> FoodRecord? {
        myFoods.first { $0.food.id == ref }
    }

    @discardableResult
    func saveToMyFoods(_ food: Food, portionGrams: Double?) -> FoodRecord {
        if let existing = savedFood(for: food.id) { return existing }
        var copy = food
        copy.portionGrams = portionGrams ?? food.portionGrams
        let record = FoodRecord(copy)
        context?.insert(record)
        save()
        reload()
        return record
    }

    func setPortion(_ record: FoodRecord, grams: Double) {
        record.portionGrams = grams
        save()
        reload()
    }

    /// Owner, 10 December 2026: a scanned food's name can say very little. The pack's name stays stored for the
    /// rules; an empty name, or the pack's own, gives it back. Meals logged before keep their name (E2).
    func rename(_ record: FoodRecord, to typed: String) {
        guard record.canRename else { return }
        let words = typed.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let name = String(words.prefix(60)).trimmingCharacters(in: .whitespaces)
        record.ownName = name == record.name ? "" : name
        save()
        reload()
        // D14: the new name can hold a "never" word.
        planChanged(.init(mustRecheck: true))
    }

    /// Lines kept from before a new name (Recent, the plan), with the name each scanned food has now.
    func namedNow<Line>(_ lines: [Line], _ food: KeyPath<Line, FoodRef>, _ name: WritableKeyPath<Line, String>)
        -> [Line] {
        let names = Dictionary(myFoods.filter(\.canRename).map { ($0.ref, $0.shownName) },
                               uniquingKeysWith: { first, _ in first })
        guard !names.isEmpty else { return lines }
        return lines.map { line in
            var line = line
            if let now = names[line[keyPath: food]] { line[keyPath: name] = now }
            return line
        }
    }

    func setLiked(_ record: FoodRecord, _ liked: Bool) {
        record.liked = liked
        save()
        reload()
        huntRulesChanged()
    }

    func removeFromMyFoods(_ record: FoodRecord) {
        context?.delete(record)
        save()
        reload()
        planChanged(.init(mustRecheck: true))
    }

    func addNever(_ word: String) {
        guard let profile else { return }
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !profile.neverWords.contains(trimmed) else { return }
        profile.neverWords.append(trimmed)
        save()
        reload()
        // E54: a planned food that is now on the "never" list is swapped.
        planChanged(.init(mustRecheck: true))
        huntRulesChanged()
    }

    func removeNever(_ word: String) {
        guard let profile else { return }
        profile.neverWords.removeAll { $0 == word }
        save()
        reload()
        huntRulesChanged()
    }

    /// "Not keen on": only the weekly hunt leaves these out, so the plan is not checked again.
    func addDisliked(_ word: String) {
        guard let profile else { return }
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !profile.dislikedWords.contains(trimmed) else { return }
        profile.dislikedWords.append(trimmed)
        save()
        reload()
        huntRulesChanged()
    }

    func removeDisliked(_ word: String) {
        guard let profile else { return }
        profile.dislikedWords.removeAll { $0 == word }
        save()
        reload()
        huntRulesChanged()
    }

    /// Search for "Type it" (step 2: on the phone, no AI) and for Recipes' search: the owner's own foods first, then CoFID
    /// (E40's order).
    func search(_ text: String) -> [Food] {
        let words = text.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return [] }
        let folded = words.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_GB"))
        // A renamed food is found by the pack's name too.
        let own = myFoods.map(\.food).filter {
            [$0.name, $0.packName].compactMap { $0 }.joined(separator: "\n").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_GB"))
                .contains(folded)
        }
        let ownRefs = Set(own.map(\.id))
        let cofid = (table?.everydaySearch(words, limit: 40) ?? []).map(\.asFood).filter { !ownRefs.contains($0.id) }
        return own + cofid
    }

    func persist() { save() }
}
