import Foundation

/// The limits over a run of days (E38): what is logged and planned on each day, so a food can be checked against its
/// day and against every 7-day window that holds it. The rules themselves are `LimitCheck.over` (E49).
struct LimitLedger {
    let targets: DayTargets
    let standIns: StandIns?
    /// Every day that can matter: 6 before the first planned day to 6 after the last.
    let days: [FoodDay]
    private let index: [FoodDay: Int]
    private(set) var loads: [LimitLoad]

    init(targets: DayTargets, standIns: StandIns?, first: FoodDay, last: FoodDay, calendar: Calendar) {
        self.targets = targets
        self.standIns = standIns
        var days: [FoodDay] = []
        var day = first.adding(days: -6, calendar: calendar)
        let end = last.adding(days: 6, calendar: calendar)
        while day <= end {
            days.append(day)
            day = day.adding(days: 1, calendar: calendar)
        }
        self.days = days
        index = Dictionary(uniqueKeysWithValues: days.enumerated().map { ($0.element, $0.offset) })
        loads = Array(repeating: LimitLoad(), count: days.count)
    }

    func position(_ day: FoodDay) -> Int? { index[day] }

    mutating func add(_ entry: LogEntry) {
        guard let at = index[entry.foodDay] else { return }
        loads[at] += LimitLoad(entry, standIns: standIns)
    }

    mutating func add(_ load: LimitLoad, at position: Int) { loads[position] += load }

    /// The limits that stop `load` on that day: those it adds to and that its day, or any 7-day window holding the
    /// day, would pass. A limit already passed stops only foods that add to it (N3).
    func blocks(_ load: LimitLoad, at position: Int) -> LimitSet {
        var broken = LimitCheck.over(day: loads[position] + load, targets: targets)
        if load.retinolUg > 0 || load.liver > 0 || load.oilyFish > 0 {
            for end in position..<min(position + 7, loads.count) {
                var week = load
                for day in max(0, end - 6)...end { week += loads[day] }
                broken.formUnion(LimitCheck.over(week: week, targets: targets))
            }
        }
        return broken.intersection(load.adds)
    }
}
