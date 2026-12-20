import Foundation

// MARK: - The species interface
//
// A creature is a `Species`: data only (names, level thresholds, phrases,
// sports that feed it, accessory and unlock rules). Logic, widget,
// notifications, backup and Strava never know which species is active: they
// only talk to this interface. The drawings live in the app (`CreatureArt`),
// keyed by `Species.id`.
//
// Adding a species = one definition file in `Species/` (registered in
// `SpeciesCatalog.all`) + its drawings (vector or images). Nothing else.

/// The five moods every species has, from worst to best. A species gives
/// each one its own name and phrases.
public enum Mood: Int, CaseIterable, Codable, Sendable, Comparable {
    case sad = 0, hungry, calm, happy, ecstatic

    public static func < (a: Mood, b: Mood) -> Bool { a.rawValue < b.rawValue }

    /// Hearts (0…4) → mood.
    public static func from(hearts: Int) -> Mood {
        Mood(rawValue: max(0, min(hearts, Mood.ecstatic.rawValue))) ?? .sad
    }

    public var key: String {
        switch self {
        case .sad: return "sad"
        case .hungry: return "hungry"
        case .calm: return "calm"
        case .happy: return "happy"
        case .ecstatic: return "ecstatic"
        }
    }
}

/// Sports, independent of the data source (Strava, Health).
public enum SportCategory: String, CaseIterable, Codable, Sendable {
    case run, ride, walk, hike, swim, ski, other

    public var label: String {
        switch self {
        case .run: return "Corsa"
        case .ride: return "Bici"
        case .walk: return "Camminata"
        case .hike: return "Escursione"
        case .swim: return "Nuoto"
        case .ski: return "Sci"
        case .other: return "Altro"
        }
    }

    public var symbol: String {
        switch self {
        case .run: return "figure.run"
        case .ride: return "bicycle"
        case .walk: return "figure.walk"
        case .hike: return "figure.hiking"
        case .swim: return "figure.pool.swim"
        case .ski: return "figure.skiing.downhill"
        case .other: return "figure.mixed.cardio"
        }
    }

    /// Strava `sport_type` (or legacy `type`).
    public static func fromStrava(_ s: String) -> SportCategory {
        switch s {
        case "Run", "TrailRun", "VirtualRun": return .run
        case "Ride", "VirtualRide", "GravelRide", "MountainBikeRide", "Velomobile", "Handcycle": return .ride
        case "Walk": return .walk
        case "Hike": return .hike
        case "Swim": return .swim
        case "AlpineSki", "BackcountrySki", "NordicSki", "Snowboard", "RollerSki": return .ski
        default: return .other
        }
    }
}

public struct SpeciesLevel: Equatable, Sendable {
    public var name: String
    /// Total km (of the sports that feed the species) needed to reach it.
    public var minKm: Double

    public init(_ name: String, minKm: Double) {
        self.name = name
        self.minKm = minKm
    }
}

/// How hunger turns into hearts.
public struct HungerRules: Equatable, Sendable {
    /// Hours since the last meal: below the first = all meal hearts, each
    /// threshold passed loses one. `[20, 44, 68]` → 3, 2, 1, 0 hearts.
    public var mealHeartHours: [Double]
    /// A cuddle within these hours adds one heart.
    public var cuddleHours: Double
    public var cuddleBonus: Int

    public init(mealHeartHours: [Double], cuddleHours: Double = 24, cuddleBonus: Int = 1) {
        self.mealHeartHours = mealHeartHours
        self.cuddleHours = cuddleHours
        self.cuddleBonus = cuddleBonus
    }

    public var maxHearts: Int { mealHeartHours.count + cuddleBonus }
}

/// Where an accessory goes: two accessories never share a slot (the first
/// matching rule wins).
public enum AccessorySlot: String, Sendable, CaseIterable {
    case head, eyes, neck, body, chest, feet
}

public indirect enum Condition: Equatable, Sendable {
    case always
    case raining
    case temperatureAtLeast(Double)
    case temperatureAtMost(Double)
    /// Months 1…12.
    case months(Set<Int>)
    /// Calendar weekday: 1 = Sunday … 7 = Saturday.
    case weekday(Int)
    /// After the date of a milestone (e.g. a marathon) has passed.
    case afterMilestone(String)
    case all([Condition])
    case any([Condition])
}

public struct AccessoryRule: Equatable, Sendable {
    /// Drawing id (the art draws it), e.g. "raincoat".
    public var id: String
    public var name: String
    public var slots: Set<AccessorySlot>
    public var condition: Condition

    public init(_ id: String, name: String, slots: Set<AccessorySlot>, when condition: Condition) {
        self.id = id
        self.name = name
        self.slots = slots
        self.condition = condition
    }
}

/// When a species becomes available.
public indirect enum UnlockRule: Equatable, Sendable {
    case always
    /// Total km of these sports (whole history).
    case totalKm(Set<SportCategory>, Double)
    /// Km of these sports in a single activity (e.g. the first marathon).
    case singleActivityKm(Set<SportCategory>, Double)
    case afterMilestone(String)
    case all([UnlockRule])
    case any([UnlockRule])
}

public struct Species: Identifiable, Sendable {
    public var id: String
    /// Name of the species ("Paperella").
    public var name: String
    /// Default name of the pet (the user can rename it).
    public var defaultPetName: String
    /// Ascending km thresholds; levels never go down.
    public var levels: [SpeciesLevel]
    public var feeds: Set<SportCategory>
    public var hunger: HungerRules
    /// Mood names in this species' words ("Felicissima").
    public var moodNames: [Mood: String]
    /// Silly phrases per mood, shown in rotation.
    public var phrases: [Mood: [String]]
    /// In priority order.
    public var accessories: [AccessoryRule]
    public var unlock: UnlockRule
    /// true = counts all the km since the beginning of the history (starts
    /// at the right level); false = only km after adoption.
    public var countsHistory: Bool
    /// Accent colour (hex) used by the UI for this species.
    public var accentHex: String
    /// Short description for the gallery.
    public var blurb: String

    public init(id: String, name: String, defaultPetName: String, levels: [SpeciesLevel], feeds: Set<SportCategory>,
                hunger: HungerRules, moodNames: [Mood: String], phrases: [Mood: [String]], accessories: [AccessoryRule],
                unlock: UnlockRule, countsHistory: Bool, accentHex: String, blurb: String) {
        self.id = id
        self.name = name
        self.defaultPetName = defaultPetName
        self.levels = levels
        self.feeds = feeds
        self.hunger = hunger
        self.moodNames = moodNames
        self.phrases = phrases
        self.accessories = accessories
        self.unlock = unlock
        self.countsHistory = countsHistory
        self.accentHex = accentHex
        self.blurb = blurb
    }

    public func moodName(_ m: Mood) -> String { moodNames[m] ?? m.key }

    /// Level index reached with these km.
    public func levelIndex(forKm km: Double) -> Int {
        var idx = 0
        for (i, l) in levels.enumerated() where km >= l.minKm { idx = i }
        return idx
    }

    public func levelName(_ i: Int) -> String { levels[max(0, min(i, levels.count - 1))].name }
}
