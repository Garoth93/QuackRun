import Foundation

// MARK: - JSON

public enum QuackJSON {
    public static func encoder(compact: Bool = true) -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        e.outputFormatting = compact ? [.sortedKeys] : [.sortedKeys, .prettyPrinted]
        return e
    }

    public static var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }
}

extension KeyedDecodingContainer {
    /// Missing or unreadable field → default: old files keep loading when
    /// fields are added.
    func value<T: Decodable>(_ key: Key, _ fallback: @autoclosure () -> T) -> T {
        ((try? decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback()
    }
}

// MARK: - Activities

public enum DataSource: String, Codable, CaseIterable, Sendable {
    case strava, health

    public var label: String { self == .strava ? "Strava" : "Salute (Apple)" }
}

/// One workout, whatever the source. Shared by all species: each one eats
/// the categories it likes.
public struct ActivityRecord: Codable, Equatable, Identifiable, Sendable {
    /// "strava:<id>" or "health:<uuid>".
    public var id: String
    public var source: DataSource
    public var name: String
    public var category: SportCategory
    public var start: Date
    public var end: Date
    public var distanceKm: Double
    public var lat: Double?
    public var lon: Double?

    public init(id: String, source: DataSource, name: String, category: SportCategory, start: Date, end: Date,
                distanceKm: Double, lat: Double? = nil, lon: Double? = nil) {
        self.id = id
        self.source = source
        self.name = name
        self.category = category
        self.start = start
        self.end = end
        self.distanceKm = distanceKm
        self.lat = lat
        self.lon = lon
    }
}

// MARK: - Milestones (races)

public struct Milestone: Codable, Equatable, Identifiable, Sendable {
    public static let copenhagenID = "copenhagen2027"

    public var id: String
    public var name: String
    public var date: Date
    public var distanceKm: Double?

    public init(id: String, name: String, date: Date, distanceKm: Double? = nil) {
        self.id = id
        self.name = name
        self.date = date
        self.distanceKm = distanceKm
    }

    /// Copenhagen Marathon 2027: Sunday 9 May 2027, start 9:30 (Copenhagen).
    public static var copenhagen: Milestone {
        var c = DateComponents()
        c.year = 2027; c.month = 5; c.day = 9; c.hour = 9; c.minute = 30
        c.timeZone = TimeZone(identifier: "Europe/Copenhagen")
        let date = Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSince1970: 1_809_847_800)
        return Milestone(id: copenhagenID, name: "Maratona di Copenhagen", date: date, distanceKm: 42.195)
    }

    /// The milestone counts as passed at the end of its day (race finished).
    public func isPassed(now: Date, calendar: Calendar = .current) -> Bool {
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) ?? date
        return now >= endOfDay
    }

    public func daysLeft(now: Date, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
    }
}

// MARK: - Weather

public struct WeatherHour: Codable, Equatable, Sendable {
    public var time: Date
    public var temperature: Double
    public var precipitation: Double
    public var code: Int

    public init(time: Date, temperature: Double, precipitation: Double, code: Int) {
        self.time = time
        self.temperature = temperature
        self.precipitation = precipitation
        self.code = code
    }

    /// WMO codes: drizzle, rain, showers, thunderstorm.
    public var isRaining: Bool {
        let rainy: Set<Int> = [51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 80, 81, 82, 95, 96, 99]
        return rainy.contains(code) || precipitation >= 0.3
    }

    public var isSnowing: Bool { [71, 73, 75, 77, 85, 86].contains(code) }

    public var symbol: String {
        if isSnowing { return "cloud.snow.fill" }
        if isRaining { return code >= 95 ? "cloud.bolt.rain.fill" : "cloud.rain.fill" }
        switch code {
        case 0: return "sun.max.fill"
        case 1, 2: return "cloud.sun.fill"
        case 45, 48: return "cloud.fog.fill"
        default: return "cloud.fill"
        }
    }
}

public struct WeatherSnapshot: Codable, Equatable, Sendable {
    public var fetchedAt: Date
    public var lat: Double
    public var lon: Double
    public var hours: [WeatherHour]

    public init(fetchedAt: Date, lat: Double, lon: Double, hours: [WeatherHour]) {
        self.fetchedAt = fetchedAt
        self.lat = lat
        self.lon = lon
        self.hours = hours
    }

    /// The hour containing `date`; nil when the forecast doesn't cover it
    /// (more than 3 hours away from the data).
    public func at(_ date: Date) -> WeatherHour? {
        guard let best = hours.min(by: { abs($0.time.timeIntervalSince(date)) < abs($1.time.timeIntervalSince(date)) }) else { return nil }
        return abs(best.time.timeIntervalSince(date)) <= 3 * 3600 ? best : nil
    }
}

// MARK: - Per-species state

/// Saved separately for every species: km, level, last meal.
public struct SpeciesState: Codable, Equatable, Sendable {
    public var speciesID: String
    public var petName: String?
    public var adoptedAt: Date
    /// Km eaten (recomputed from the activities).
    public var totalKm: Double
    /// Highest level reached: never goes down.
    public var levelReached: Int
    /// Level set by hand (nil = automatic).
    public var manualLevel: Int?
    /// End of the last activity that fed it.
    public var lastActivityMeal: Date?
    /// "Eat" button (app or widget).
    public var lastManualMeal: Date?
    public var lastCuddle: Date?
    /// Level already celebrated in the app (level-up animation once).
    public var celebratedLevel: Int

    public init(speciesID: String, adoptedAt: Date) {
        self.speciesID = speciesID
        self.adoptedAt = adoptedAt
        totalKm = 0
        levelReached = 0
        celebratedLevel = 0
    }

    enum CodingKeys: String, CodingKey {
        case speciesID, petName, adoptedAt, totalKm, levelReached, manualLevel, lastActivityMeal, lastManualMeal, lastCuddle, celebratedLevel
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        speciesID = try c.decode(String.self, forKey: .speciesID)
        petName = c.value(.petName, nil)
        adoptedAt = c.value(.adoptedAt, Date())
        totalKm = c.value(.totalKm, 0)
        levelReached = c.value(.levelReached, 0)
        manualLevel = c.value(.manualLevel, nil)
        lastActivityMeal = c.value(.lastActivityMeal, nil)
        lastManualMeal = c.value(.lastManualMeal, nil)
        lastCuddle = c.value(.lastCuddle, nil)
        celebratedLevel = c.value(.celebratedLevel, levelReached)
    }

    /// The most recent meal; a just-adopted creature counts as fed.
    public var lastMeal: Date {
        [lastActivityMeal, lastManualMeal].compactMap { $0 }.max() ?? adoptedAt
    }
}

// MARK: - Settings

public struct Settings: Codable, Equatable, Sendable {
    public var source: DataSource = .strava
    public var notifications = true
    public var cloudBackup = true
    public var milestones: [Milestone] = [.copenhagen]
    /// Weather position chosen by the user; nil = start of the latest activity.
    public var weatherLat: Double?
    public var weatherLon: Double?
    public var weatherPlace: String?

    public init() {}

    enum CodingKeys: String, CodingKey {
        case source, notifications, cloudBackup, milestones, weatherLat, weatherLon, weatherPlace
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        source = c.value(.source, d.source)
        notifications = c.value(.notifications, d.notifications)
        cloudBackup = c.value(.cloudBackup, d.cloudBackup)
        milestones = c.value(.milestones, d.milestones)
        weatherLat = c.value(.weatherLat, nil)
        weatherLon = c.value(.weatherLon, nil)
        weatherPlace = c.value(.weatherPlace, nil)
    }

    public func milestone(_ id: String) -> Milestone? { milestones.first { $0.id == id } }

    /// Next milestone not passed yet.
    public func nextMilestone(now: Date, calendar: Calendar = .current) -> Milestone? {
        milestones.filter { !$0.isPassed(now: now, calendar: calendar) }.min { $0.date < $1.date }
    }
}

// MARK: - Sync states

public struct HealthSyncState: Codable, Equatable, Sendable {
    public var authorized = false
    public var lastSync: Date?
    public var lastError: String?

    public init() {}
}

// MARK: - App data

/// Everything the app keeps. Lives in the App Group, so the widget reads it
/// and its buttons (eat, cuddle) write it.
public struct AppData: Codable, Equatable, Sendable {
    public static let fileName = "quackrun-data.json"

    public var version = 1
    public var revision = 0
    public var activeSpeciesID: String = SpeciesCatalog.defaultID
    public var species: [String: SpeciesState] = [:]
    public var activities: [ActivityRecord] = []
    public var settings = Settings()
    public var weather: WeatherSnapshot?
    public var strava = StravaSyncState()
    public var health = HealthSyncState()

    public init() {}

    enum CodingKeys: String, CodingKey {
        case version, revision, activeSpeciesID, species, activities, settings, weather, strava, health
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = c.value(.version, 1)
        revision = c.value(.revision, 0)
        activeSpeciesID = c.value(.activeSpeciesID, SpeciesCatalog.defaultID)
        species = c.value(.species, [:])
        activities = c.value(.activities, [])
        settings = c.value(.settings, Settings())
        weather = c.value(.weather, nil)
        strava = c.value(.strava, StravaSyncState())
        health = c.value(.health, HealthSyncState())
    }

    public var activeSpecies: Species { SpeciesCatalog.species(activeSpeciesID) }

    public func state(_ speciesID: String) -> SpeciesState? { species[speciesID] }

    /// Activities of the selected source (switching source never counts twice).
    public var sourceActivities: [ActivityRecord] { activities.filter { $0.source == settings.source } }

    public var isEmpty: Bool {
        activities.isEmpty && species.values.allSatisfy { $0.lastManualMeal == nil && $0.lastCuddle == nil && $0.manualLevel == nil }
    }

    public func encoded() throws -> Data { try QuackJSON.encoder().encode(self) }

    public static func decode(_ data: Data) throws -> AppData { try QuackJSON.decoder.decode(AppData.self, from: data) }

    /// Adds new activities (same id = replaced), newest last.
    public mutating func upsert(_ records: [ActivityRecord]) {
        guard !records.isEmpty else { return }
        var byID = Dictionary(activities.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for r in records { byID[r.id] = r }
        activities = byID.values.sorted { $0.start < $1.start }
    }
}
