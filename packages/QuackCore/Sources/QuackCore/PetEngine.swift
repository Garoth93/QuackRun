import Foundation

/// Everything the UI and the widget show about a creature at a moment.
public struct PetStatus: Equatable, Sendable {
    public var speciesID: String
    public var petName: String
    public var level: Int
    public var levelName: String
    public var levelCount: Int
    public var totalKm: Double
    /// Km of the next level (nil at the top).
    public var nextLevelKm: Double?
    public var nextLevelName: String?
    /// 0…1 towards the next level.
    public var progress: Double
    public var hearts: Int
    public var maxHearts: Int
    public var mood: Mood
    public var moodName: String
    public var accessories: [String]
    public var phrase: String
    public var lastMeal: Date
    public var weather: WeatherHour?
}

/// The logic of every creature. Knows nothing about a specific species:
/// it reads the `Species` data.
public enum PetEngine {

    // MARK: Hearts and mood

    public static func hearts(species: Species, state: SpeciesState, now: Date) -> Int {
        let hours = now.timeIntervalSince(state.lastMeal) / 3600
        var h = species.hunger.mealHeartHours.filter { hours < $0 }.count
        if let c = state.lastCuddle, now.timeIntervalSince(c) < species.hunger.cuddleHours * 3600, now >= c {
            h += species.hunger.cuddleBonus
        }
        return min(h, species.hunger.maxHearts)
    }

    public static func mood(hearts: Int) -> Mood { Mood.from(hearts: hearts) }

    // MARK: Level

    /// Level shown: set by hand, else the highest reached (never goes down).
    public static func level(species: Species, state: SpeciesState) -> Int {
        let top = species.levels.count - 1
        if let m = state.manualLevel { return max(0, min(m, top)) }
        return max(0, min(max(state.levelReached, species.levelIndex(forKm: state.totalKm)), top))
    }

    // MARK: Accessories

    public static func matches(_ c: Condition, weather: WeatherHour?, settings: Settings, now: Date, calendar: Calendar) -> Bool {
        switch c {
        case .always: return true
        case .raining: return weather?.isRaining ?? false
        case .temperatureAtLeast(let t): return weather.map { $0.temperature >= t } ?? false
        case .temperatureAtMost(let t): return weather.map { $0.temperature <= t } ?? false
        case .months(let m): return m.contains(calendar.component(.month, from: now))
        case .weekday(let d): return calendar.component(.weekday, from: now) == d
        case .afterMilestone(let id): return settings.milestone(id)?.isPassed(now: now, calendar: calendar) ?? false
        case .all(let list): return list.allSatisfy { matches($0, weather: weather, settings: settings, now: now, calendar: calendar) }
        case .any(let list): return list.contains { matches($0, weather: weather, settings: settings, now: now, calendar: calendar) }
        }
    }

    /// Accessory ids, in rule order; one per slot.
    public static func accessories(species: Species, weather: WeatherHour?, settings: Settings, now: Date,
                                   calendar: Calendar = .current) -> [String] {
        var taken = Set<AccessorySlot>()
        var out: [String] = []
        for rule in species.accessories where taken.isDisjoint(with: rule.slots) {
            if matches(rule.condition, weather: weather, settings: settings, now: now, calendar: calendar) {
                out.append(rule.id)
                taken.formUnion(rule.slots)
            }
        }
        return out
    }

    // MARK: Phrases

    /// Rotates every two hours (same phrase in app and widget); `offset`
    /// moves to the next one (tap in the app).
    public static func phrase(species: Species, mood: Mood, now: Date, offset: Int = 0) -> String {
        let list = species.phrases[mood] ?? []
        guard !list.isEmpty else { return "" }
        let slot = Int(now.timeIntervalSince1970 / 7200)
        let i = ((slot + offset + mood.rawValue * 7) % list.count + list.count) % list.count
        return list[i]
    }

    // MARK: Status

    public static func status(data: AppData, speciesID: String? = nil, now: Date, calendar: Calendar = .current,
                              phraseOffset: Int = 0) -> PetStatus {
        let species = SpeciesCatalog.species(speciesID ?? data.activeSpeciesID)
        let state = data.species[species.id] ?? SpeciesState(speciesID: species.id, adoptedAt: now)
        let lvl = level(species: species, state: state)
        let h = hearts(species: species, state: state, now: now)
        let m = mood(hearts: h)
        let weather = data.weather?.at(now)
        let next = lvl + 1 < species.levels.count ? species.levels[lvl + 1] : nil
        let curMin = species.levels[lvl].minKm
        var progress = 1.0
        if let next, next.minKm > curMin {
            progress = max(0, min(1, (state.totalKm - curMin) / (next.minKm - curMin)))
        }
        return PetStatus(
            speciesID: species.id,
            petName: state.petName?.trimmingCharacters(in: .whitespaces).isEmpty == false ? state.petName! : species.defaultPetName,
            level: lvl, levelName: species.levelName(lvl), levelCount: species.levels.count,
            totalKm: state.totalKm, nextLevelKm: next?.minKm, nextLevelName: next?.name, progress: progress,
            hearts: h, maxHearts: species.hunger.maxHearts, mood: m, moodName: species.moodName(m),
            accessories: accessories(species: species, weather: weather, settings: data.settings, now: now, calendar: calendar),
            phrase: phrase(species: species, mood: m, now: now, offset: phraseOffset),
            lastMeal: state.lastMeal, weather: weather)
    }

    // MARK: Unlock

    public static func isUnlocked(_ rule: UnlockRule, data: AppData, now: Date, calendar: Calendar = .current) -> Bool {
        progress(rule, data: data, now: now, calendar: calendar) >= 1
    }

    /// 0…1 towards the unlock.
    public static func progress(_ rule: UnlockRule, data: AppData, now: Date, calendar: Calendar = .current) -> Double {
        let acts = data.sourceActivities
        switch rule {
        case .always: return 1
        case .totalKm(let cats, let km):
            let total = acts.filter { cats.contains($0.category) }.reduce(0) { $0 + $1.distanceKm }
            return km <= 0 ? 1 : min(1, total / km)
        case .singleActivityKm(let cats, let km):
            let best = acts.filter { cats.contains($0.category) }.map(\.distanceKm).max() ?? 0
            return km <= 0 ? 1 : min(1, best / km)
        case .afterMilestone(let id):
            guard let m = data.settings.milestone(id) else { return 0 }
            return m.isPassed(now: now, calendar: calendar) ? 1 : 0
        case .all(let list):
            return list.map { progress($0, data: data, now: now, calendar: calendar) }.min() ?? 1
        case .any(let list):
            return list.map { progress($0, data: data, now: now, calendar: calendar) }.max() ?? 0
        }
    }

    public static func describe(_ rule: UnlockRule, settings: Settings) -> String {
        switch rule {
        case .always: return "Disponibile da subito"
        case .totalKm(let cats, let km):
            return "\(QuackFormat.km(km)) in totale di \(cats.map(\.label).sorted().joined(separator: " e ").lowercased())"
        case .singleActivityKm(let cats, let km):
            return "Un'uscita di \(QuackFormat.km(km)) di \(cats.map(\.label).sorted().joined(separator: " o ").lowercased())"
        case .afterMilestone(let id):
            if let m = settings.milestone(id) { return "Dopo \(m.name) (\(QuackFormat.dayMonthYear(m.date)))" }
            return "Dopo un traguardo"
        case .all(let list): return list.map { describe($0, settings: settings) }.joined(separator: " + ")
        case .any(let list): return list.map { describe($0, settings: settings) }.joined(separator: " oppure ")
        }
    }

    public static func unlockedSpecies(data: AppData, now: Date) -> [Species] {
        SpeciesCatalog.all.filter { isUnlocked($0.unlock, data: data, now: now) || data.species[$0.id] != nil }
    }

    // MARK: Recompute after a sync

    /// Km, highest level and last activity meal of every species from the
    /// activities; creates the state of newly unlocked species.
    public static func recompute(_ data: inout AppData, now: Date) {
        if !SpeciesCatalog.contains(data.activeSpeciesID) { data.activeSpeciesID = SpeciesCatalog.defaultID }
        for sp in SpeciesCatalog.all where data.species[sp.id] == nil {
            if sp.id == data.activeSpeciesID || isUnlocked(sp.unlock, data: data, now: now) {
                data.species[sp.id] = SpeciesState(speciesID: sp.id, adoptedAt: now)
            }
        }
        let acts = data.sourceActivities
        for (id, var st) in data.species {
            let sp = SpeciesCatalog.species(id)
            guard sp.id == id else { continue }
            let eaten = acts.filter { sp.feeds.contains($0.category) && (sp.countsHistory || $0.end >= st.adoptedAt) }
            st.totalKm = eaten.reduce(0) { $0 + $1.distanceKm }
            st.levelReached = max(st.levelReached, sp.levelIndex(forKm: st.totalKm))
            st.lastActivityMeal = eaten.filter { $0.end <= now.addingTimeInterval(3600) }.map(\.end).max()
            data.species[id] = st
        }
    }

    // MARK: Interactions (app and widget buttons)

    public static func feed(_ data: inout AppData, now: Date) {
        let id = data.activeSpeciesID
        var st = data.species[id] ?? SpeciesState(speciesID: id, adoptedAt: now)
        st.lastManualMeal = now
        data.species[id] = st
    }

    public static func cuddle(_ data: inout AppData, now: Date) {
        let id = data.activeSpeciesID
        var st = data.species[id] ?? SpeciesState(speciesID: id, adoptedAt: now)
        st.lastCuddle = now
        data.species[id] = st
    }

    // MARK: Stats

    public struct DayKm: Equatable, Sendable, Identifiable {
        public var id: Date { day }
        public var day: Date
        public var km: Double
        public var byCategory: [SportCategory: Double]
    }

    /// Km per day of the last `days` days (today last), sports of a species.
    public static func lastDays(_ days: Int, activities: [ActivityRecord], feeds: Set<SportCategory>, now: Date,
                                calendar: Calendar = .current) -> [DayKm] {
        let today = calendar.startOfDay(for: now)
        return (0..<days).reversed().map { back in
            let day = calendar.date(byAdding: .day, value: -back, to: today)!
            let next = calendar.date(byAdding: .day, value: 1, to: day)!
            var by: [SportCategory: Double] = [:]
            for a in activities where feeds.contains(a.category) && a.start >= day && a.start < next {
                by[a.category, default: 0] += a.distanceKm
            }
            return DayKm(day: day, km: by.values.reduce(0, +), byCategory: by)
        }
    }

    /// Consecutive days with at least one meal activity, up to today (or
    /// yesterday, if today has none yet).
    public static func streak(activities: [ActivityRecord], feeds: Set<SportCategory>, now: Date, calendar: Calendar = .current) -> Int {
        let days = Set(activities.filter { feeds.contains($0.category) }.map { calendar.startOfDay(for: $0.start) })
        var d = calendar.startOfDay(for: now)
        if !days.contains(d) { d = calendar.date(byAdding: .day, value: -1, to: d)! }
        var n = 0
        while days.contains(d) {
            n += 1
            d = calendar.date(byAdding: .day, value: -1, to: d)!
        }
        return n
    }

    // MARK: Hunger notifications

    public struct PlannedNotification: Equatable, Sendable {
        public var id: String
        public var date: Date
        public var title: String
        public var body: String
    }

    /// When hearts from meals drop to "hungry" and to "sad", moved out of the
    /// night (22–8 → 8:30).
    public static func hungerNotifications(data: AppData, now: Date, calendar: Calendar = .current) -> [PlannedNotification] {
        let sp = data.activeSpecies
        guard let st = data.species[sp.id] else { return [] }
        let name = status(data: data, now: now, calendar: calendar).petName
        let t = sp.hunger.mealHeartHours
        var out: [PlannedNotification] = []
        // Index of the threshold after which only 1 meal heart is left, and 0.
        let targets: [(Int, Mood)] = [(t.count - 2, .hungry), (t.count - 1, .sad)]
        for (i, mood) in targets where i >= 0 && i < t.count {
            let at = awake(st.lastMeal.addingTimeInterval(t[i] * 3600), calendar: calendar)
            guard at > now else { continue }
            let text = phrase(species: sp, mood: mood, now: at)
            out.append(PlannedNotification(id: "hunger-\(mood.key)", date: at,
                                           title: "\(name) è \(sp.moodName(mood).lowercased())", body: text))
        }
        return out
    }

    static func awake(_ d: Date, calendar: Calendar) -> Date {
        let h = calendar.component(.hour, from: d)
        if h >= 8 && h < 22 { return d }
        var day = calendar.startOfDay(for: d)
        if h >= 22 { day = calendar.date(byAdding: .day, value: 1, to: day)! }
        return calendar.date(bySettingHour: 8, minute: 30, second: 0, of: day) ?? d
    }

    // MARK: Widget timeline

    /// Moments when what the widget shows changes: every hour, plus the exact
    /// times hearts drop.
    public static func timelineDates(data: AppData, now: Date, hours: Int = 12) -> [Date] {
        var dates = [now]
        let start = Date(timeIntervalSince1970: (floor(now.timeIntervalSince1970 / 3600) + 1) * 3600)
        for h in 0..<hours { dates.append(start.addingTimeInterval(Double(h) * 3600)) }
        let sp = data.activeSpecies
        if let st = data.species[sp.id] {
            for t in sp.hunger.mealHeartHours { dates.append(st.lastMeal.addingTimeInterval(t * 3600 + 1)) }
            if let c = st.lastCuddle { dates.append(c.addingTimeInterval(sp.hunger.cuddleHours * 3600 + 1)) }
        }
        let end = now.addingTimeInterval(Double(hours) * 3600)
        return Array(Set(dates.filter { $0 >= now && $0 <= end })).sorted()
    }
}
