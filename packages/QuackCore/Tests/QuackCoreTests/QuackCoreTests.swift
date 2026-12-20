import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import QuackCore

// Synthetic data only.

private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
    var c = DateComponents()
    c.year = y; c.month = m; c.day = d; c.hour = h
    return utc.date(from: c)!
}

private func run(_ id: Int, km: Double, at d: Date, _ cat: SportCategory = .run, source: DataSource = .strava) -> ActivityRecord {
    ActivityRecord(id: "\(source.rawValue):\(id)", source: source, name: "Test \(id)", category: cat,
                   start: d, end: d.addingTimeInterval(3600), distanceKm: km)
}

final class CatalogTests: XCTestCase {
    func testEverySpeciesIsComplete() {
        XCTAssertFalse(SpeciesCatalog.all.isEmpty)
        XCTAssertEqual(Set(SpeciesCatalog.all.map(\.id)).count, SpeciesCatalog.all.count, "id duplicati")
        for sp in SpeciesCatalog.all {
            XCTAssertGreaterThan(sp.levels.count, 1, sp.id)
            XCTAssertEqual(sp.levels.first?.minKm, 0, sp.id)
            XCTAssertEqual(sp.levels.map(\.minKm), sp.levels.map(\.minKm).sorted(), "soglie crescenti \(sp.id)")
            XCTAssertFalse(sp.feeds.isEmpty, sp.id)
            for m in Mood.allCases {
                XCTAssertFalse((sp.phrases[m] ?? []).isEmpty, "frasi \(sp.id) \(m)")
                XCTAssertNotNil(sp.moodNames[m], "nome umore \(sp.id) \(m)")
            }
            XCTAssertEqual(sp.hunger.mealHeartHours, sp.hunger.mealHeartHours.sorted())
        }
        XCTAssertEqual(SpeciesCatalog.species(SpeciesCatalog.defaultID).unlock, .always)
    }

    func testDuckData() {
        let d = Species.duck
        XCTAssertEqual(d.levels.map(\.name), ["Uovo", "Anatroccolo", "Paperella", "Anatra", "Maratoneta"])
        XCTAssertEqual(d.levels.map(\.minKm), [0, 20, 150, 500, 1000])
        XCTAssertEqual(d.feeds, [.run, .ride])
        XCTAssertEqual(d.hunger.maxHearts, 4)
        XCTAssertEqual(d.levelIndex(forKm: 0), 0)
        XCTAssertEqual(d.levelIndex(forKm: 19.9), 0)
        XCTAssertEqual(d.levelIndex(forKm: 20), 1)
        XCTAssertEqual(d.levelIndex(forKm: 499), 2)
        XCTAssertEqual(d.levelIndex(forKm: 5000), 4)
    }

    func testUpcomingSlotsAreRulesOnly() {
        XCTAssertEqual(SpeciesCatalog.upcomingSlots.count, 2)
    }
}

final class PetTests: XCTestCase {
    let duck = Species.duck

    func state(lastMeal: Date?, cuddle: Date? = nil) -> SpeciesState {
        var s = SpeciesState(speciesID: "duck", adoptedAt: date(2020, 1, 1))
        s.lastActivityMeal = lastMeal
        s.lastCuddle = cuddle
        return s
    }

    func testHearts() {
        let now = date(2026, 6, 10)
        let h = { (hours: Double) in PetEngine.hearts(species: self.duck, state: self.state(lastMeal: now.addingTimeInterval(-hours * 3600)), now: now) }
        XCTAssertEqual(h(1), 3)
        XCTAssertEqual(h(19.9), 3)
        XCTAssertEqual(h(20), 2)
        XCTAssertEqual(h(43), 2)
        XCTAssertEqual(h(44), 1)
        XCTAssertEqual(h(67), 1)
        XCTAssertEqual(h(68), 0)
        XCTAssertEqual(h(200), 0)
    }

    func testCuddleBonus() {
        let now = date(2026, 6, 10)
        let fed = now.addingTimeInterval(-3600)
        XCTAssertEqual(PetEngine.hearts(species: duck, state: state(lastMeal: fed, cuddle: now.addingTimeInterval(-3600)), now: now), 4)
        XCTAssertEqual(PetEngine.hearts(species: duck, state: state(lastMeal: fed, cuddle: now.addingTimeInterval(-25 * 3600)), now: now), 3)
        let hungry = now.addingTimeInterval(-70 * 3600)
        XCTAssertEqual(PetEngine.hearts(species: duck, state: state(lastMeal: hungry, cuddle: now), now: now), 1)
    }

    func testMood() {
        XCTAssertEqual(PetEngine.mood(hearts: 0), .sad)
        XCTAssertEqual(PetEngine.mood(hearts: 1), .hungry)
        XCTAssertEqual(PetEngine.mood(hearts: 2), .calm)
        XCTAssertEqual(PetEngine.mood(hearts: 3), .happy)
        XCTAssertEqual(PetEngine.mood(hearts: 4), .ecstatic)
        XCTAssertEqual(duck.moodName(.ecstatic), "Felicissima")
    }

    func testManualMealCounts() {
        let now = date(2026, 6, 10)
        var s = state(lastMeal: now.addingTimeInterval(-100 * 3600))
        s.lastManualMeal = now.addingTimeInterval(-60)
        XCTAssertEqual(PetEngine.hearts(species: duck, state: s, now: now), 3)
    }

    func testLevelNeverGoesDownAndManualWins() {
        var s = state(lastMeal: nil)
        s.totalKm = 600
        s.levelReached = 3
        XCTAssertEqual(PetEngine.level(species: duck, state: s), 3)
        s.totalKm = 10   // e.g. source switched: the level stays
        XCTAssertEqual(PetEngine.level(species: duck, state: s), 3)
        s.manualLevel = 1
        XCTAssertEqual(PetEngine.level(species: duck, state: s), 1)
        s.manualLevel = 99
        XCTAssertEqual(PetEngine.level(species: duck, state: s), 4)
    }

    func testRecomputeStartsAtTheRightLevel() {
        var data = AppData()
        let now = date(2026, 6, 10)
        data.upsert((0..<30).map { run($0, km: 10, at: date(2025, 1, 1).addingTimeInterval(Double($0) * 86_400)) })
        data.upsert([run(100, km: 50, at: date(2025, 3, 1), .ride), run(101, km: 999, at: date(2025, 3, 2), .swim)])
        PetEngine.recompute(&data, now: now)
        let st = data.species["duck"]!
        XCTAssertEqual(st.totalKm, 350, accuracy: 0.001)
        XCTAssertEqual(st.levelReached, 2)
        XCTAssertEqual(st.lastActivityMeal, date(2025, 3, 1).addingTimeInterval(3600))
        let status = PetEngine.status(data: data, now: now, calendar: utc)
        XCTAssertEqual(status.levelName, "Paperella")
        XCTAssertEqual(status.nextLevelName, "Anatra")
        XCTAssertEqual(status.progress, 200.0 / 350.0, accuracy: 0.001)
    }

    func testOnlySelectedSourceCounts() {
        var data = AppData()
        data.upsert([run(1, km: 30, at: date(2026, 1, 1)), run(2, km: 30, at: date(2026, 1, 1), source: .health)])
        PetEngine.recompute(&data, now: date(2026, 2, 1))
        XCTAssertEqual(data.species["duck"]!.totalKm, 30, accuracy: 0.001)
    }

    func testFeedAndCuddle() {
        var data = AppData()
        let now = date(2026, 6, 10)
        PetEngine.recompute(&data, now: now.addingTimeInterval(-200 * 3600))
        XCTAssertEqual(PetEngine.status(data: data, now: now).hearts, 0)
        PetEngine.feed(&data, now: now)
        XCTAssertEqual(PetEngine.status(data: data, now: now).hearts, 3)
        PetEngine.cuddle(&data, now: now)
        let s = PetEngine.status(data: data, now: now)
        XCTAssertEqual(s.hearts, 4)
        XCTAssertEqual(s.mood, .ecstatic)
    }

    func testPhraseRotation() {
        let now = date(2026, 6, 10)
        let a = PetEngine.phrase(species: duck, mood: .happy, now: now)
        XCTAssertTrue(duck.phrases[.happy]!.contains(a))
        XCTAssertEqual(a, PetEngine.phrase(species: duck, mood: .happy, now: now.addingTimeInterval(60)))
        XCTAssertNotEqual(a, PetEngine.phrase(species: duck, mood: .happy, now: now, offset: 1))
    }
}

final class AccessoryTests: XCTestCase {
    let duck = Species.duck
    let settings = Settings()

    func acc(_ weather: WeatherHour?, _ now: Date) -> [String] {
        PetEngine.accessories(species: duck, weather: weather, settings: settings, now: now, calendar: utc)
    }

    func w(_ t: Double, code: Int = 0, rain: Double = 0) -> WeatherHour {
        WeatherHour(time: Date(), temperature: t, precipitation: rain, code: code)
    }

    func testWeatherAndSeason() {
        let wednesdayJune = date(2026, 6, 10)
        XCTAssertEqual(acc(w(20), wednesdayJune), [])
        XCTAssertEqual(acc(w(28), wednesdayJune), ["sunglasses"])
        XCTAssertEqual(acc(w(18, code: 63), wednesdayJune), ["raincoat"])
        XCTAssertEqual(acc(w(5), date(2026, 11, 4)), ["scarf"])
        XCTAssertEqual(acc(w(2), date(2026, 1, 14)), ["ski", "scarf"])
        XCTAssertEqual(acc(nil, date(2026, 12, 16)), ["ski"])
    }

    func testSundayRaceShirtLosesToRain() {
        let sunday = date(2026, 6, 14)
        XCTAssertEqual(utc.component(.weekday, from: sunday), 1)
        XCTAssertEqual(acc(w(20), sunday), ["raceShirt"])
        XCTAssertEqual(acc(w(20, code: 61), sunday), ["raincoat"])
    }

    func testMedalAfterCopenhagen() {
        let m = Milestone.copenhagen
        XCTAssertEqual(Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "Europe/Copenhagen")!, from: m.date).day, 9)
        XCTAssertFalse(acc(w(15), date(2027, 5, 9, 8)).contains("medal"))
        XCTAssertTrue(acc(w(15), date(2027, 5, 10, 10)).contains("medal"))
        var s = Settings()
        s.milestones = [Milestone(id: Milestone.copenhagenID, name: "Test", date: date(2026, 1, 1))]
        XCTAssertTrue(PetEngine.accessories(species: duck, weather: nil, settings: s, now: date(2026, 6, 10), calendar: utc).contains("medal"))
    }
}

final class UnlockTests: XCTestCase {
    func testRules() {
        var data = AppData()
        let now = date(2026, 6, 10)
        data.upsert([run(1, km: 600, at: date(2026, 1, 1), .ride), run(2, km: 42.2, at: date(2026, 2, 1))])
        XCTAssertTrue(PetEngine.isUnlocked(.always, data: data, now: now))
        XCTAssertEqual(PetEngine.progress(.totalKm([.ride], 1000), data: data, now: now), 0.6, accuracy: 0.001)
        XCTAssertTrue(PetEngine.isUnlocked(.singleActivityKm([.run], 42), data: data, now: now))
        XCTAssertFalse(PetEngine.isUnlocked(.afterMilestone(Milestone.copenhagenID), data: data, now: now))
        XCTAssertTrue(PetEngine.isUnlocked(.afterMilestone(Milestone.copenhagenID), data: data, now: date(2027, 6, 1)))
        XCTAssertFalse(PetEngine.isUnlocked(.all([.always, .totalKm([.ride], 1000)]), data: data, now: now))
        XCTAssertTrue(PetEngine.isUnlocked(.any([.always, .totalKm([.ride], 1000)]), data: data, now: now))
        XCTAssertFalse(PetEngine.describe(.totalKm([.ride], 1000), settings: data.settings).isEmpty)
    }
}

final class StatsTests: XCTestCase {
    func testLastSevenDaysAndStreak() {
        let now = date(2026, 6, 10, 18)
        let acts = [run(1, km: 5, at: date(2026, 6, 10, 7)), run(2, km: 20, at: date(2026, 6, 9, 7), .ride),
                    run(3, km: 8, at: date(2026, 6, 8, 7)), run(4, km: 3, at: date(2026, 6, 1, 7)),
                    run(5, km: 4, at: date(2026, 6, 6, 7), .swim)]
        let days = PetEngine.lastDays(7, activities: acts, feeds: [.run, .ride], now: now, calendar: utc)
        XCTAssertEqual(days.count, 7)
        XCTAssertEqual(days.last?.km, 5)
        XCTAssertEqual(days[5].km, 20)
        XCTAssertEqual(days.map(\.km).reduce(0, +), 33)
        XCTAssertEqual(PetEngine.streak(activities: acts, feeds: [.run, .ride], now: now, calendar: utc), 3)
    }

    func testCountdown() {
        let m = Milestone(id: "x", name: "X", date: date(2026, 6, 20))
        XCTAssertEqual(m.daysLeft(now: date(2026, 6, 10), calendar: utc), 10)
        var s = Settings()
        s.milestones = [m]
        XCTAssertEqual(s.nextMilestone(now: date(2026, 6, 10), calendar: utc)?.id, "x")
        XCTAssertNil(s.nextMilestone(now: date(2026, 6, 22), calendar: utc))
    }

    func testHungerNotificationsAvoidTheNight() {
        var data = AppData()
        PetEngine.recompute(&data, now: date(2026, 6, 1))
        PetEngine.feed(&data, now: date(2026, 6, 10, 2))   // 02:00 UTC
        let n = PetEngine.hungerNotifications(data: data, now: date(2026, 6, 10, 3), calendar: utc)
        XCTAssertEqual(n.count, 2)
        // 02:00 + 44h = 22:00 → next morning 8:30.
        XCTAssertEqual(utc.component(.hour, from: n[0].date), 8)
        XCTAssertTrue(n[0].title.contains("affamata"))
        XCTAssertTrue(n.allSatisfy { utc.component(.hour, from: $0.date) >= 8 && utc.component(.hour, from: $0.date) < 22 })
    }

    func testTimelineDates() {
        var data = AppData()
        let now = date(2026, 6, 10, 10)
        PetEngine.recompute(&data, now: now)
        PetEngine.feed(&data, now: now.addingTimeInterval(-19.5 * 3600))
        let dates = PetEngine.timelineDates(data: data, now: now)
        XCTAssertEqual(dates.first, now)
        XCTAssertTrue(dates.contains(now.addingTimeInterval(0.5 * 3600 + 1)))
        XCTAssertEqual(dates, dates.sorted())
    }
}

final class DataTests: XCTestCase {
    func testRoundTripAndBackup() throws {
        var data = AppData()
        data.upsert([run(1, km: 10, at: date(2026, 1, 1))])
        PetEngine.recompute(&data, now: date(2026, 1, 2))
        PetEngine.cuddle(&data, now: date(2026, 1, 2))
        data.strava.rate.shortUsage = 50
        let back = try AppData.decode(try data.encoded())
        XCTAssertEqual(back, data)
        let file = BackupFile(data: data, now: date(2026, 1, 3))
        let decoded = try BackupFile.decode(try file.encoded())
        XCTAssertEqual(decoded.data.species["duck"]?.lastCuddle, date(2026, 1, 2))
        XCTAssertEqual(decoded.data.strava.rate, RateLimitState())
        XCTAssertEqual(CloudBackupPlan.fingerprint(file), CloudBackupPlan.fingerprint(BackupFile(data: data, now: date(2027, 1, 1))))
    }

    func testOldFilesStillDecode() throws {
        let json = #"{"activeSpeciesID":"duck","species":{"duck":{"speciesID":"duck","totalKm":12}}}"#
        let d = try AppData.decode(Data(json.utf8))
        XCTAssertEqual(d.species["duck"]?.totalKm, 12)
        XCTAssertEqual(d.settings.milestones.first?.id, Milestone.copenhagenID)
        XCTAssertThrowsError(try BackupFile.decode(Data(#"{"app":"Altro"}"#.utf8)))
    }

    func testUpsertDeduplicates() {
        var d = AppData()
        d.upsert([run(1, km: 1, at: date(2026, 1, 2)), run(2, km: 1, at: date(2026, 1, 1))])
        d.upsert([run(1, km: 5, at: date(2026, 1, 2))])
        XCTAssertEqual(d.activities.count, 2)
        XCTAssertEqual(d.activities.last?.distanceKm, 5)
    }

    func testBackupNames() {
        let names = ["QuackRun-backup-latest.json", ".QuackRun-backup-2026-01-02.json.icloud", "QuackRun-backup-2026-01-03.json", "altro.txt"]
        let e = CloudBackupPlan.entries(fromFileNames: names)
        XCTAssertEqual(e.map(\.name), ["QuackRun-backup-latest.json", "QuackRun-backup-2026-01-03.json", "QuackRun-backup-2026-01-02.json"])
        XCTAssertEqual(CloudBackupPlan.namesToPrune(names, keep: 1), ["QuackRun-backup-2026-01-02.json"])
    }
}

final class StravaTests: XCTestCase {
    struct FakeTransport: HTTPTransport {
        let pages: [Int: Data]
        func send(_ request: URLRequest) async throws -> HTTPResponse {
            let url = request.url!.absoluteString
            if url.contains("oauth/token") {
                return HTTPResponse(status: 200, headers: [:], body: Data(#"{"access_token":"a2","refresh_token":"r2","expires_at":4102444800}"#.utf8))
            }
            let page = Int(URLComponents(string: url)!.queryItems!.first { $0.name == "page" }!.value!)!
            return HTTPResponse(status: 200, headers: ["X-ReadRateLimit-Usage": "1,1", "X-ReadRateLimit-Limit": "100,1000"], body: pages[page] ?? Data("[]".utf8))
        }
    }

    func summaries(_ range: Range<Int>) -> Data {
        let list = range.map { i in
            StravaSummary(id: Int64(i), name: "A\(i)", sport_type: i % 2 == 0 ? "Run" : "GravelRide",
                          start_date: "2025-01-01T07:00:00Z", distance: 10_000, elapsed_time: 3600, start_latlng: [10, 20])
        }
        return try! JSONEncoder().encode(list)
    }

    func testFullHistoryThenIncremental() async {
        let transport = FakeTransport(pages: [1: summaries(0..<200), 2: summaries(200..<250)])
        let expired = StravaTokens(accessToken: "a", refreshToken: "r", expiresAt: Date(timeIntervalSince1970: 0))
        let client = StravaClient(config: StravaConfig(clientID: "1", clientSecret: "s"), tokens: expired, transport: transport)
        let r = await StravaActivitySync.run(client: client, state: StravaSyncState())
        XCTAssertNil(r.state.lastError)
        XCTAssertEqual(r.records.count, 250)
        XCTAssertTrue(r.state.historyDone)
        XCTAssertEqual(r.state.page, 1)
        XCTAssertEqual(r.tokens?.accessToken, "a2")
        XCTAssertEqual(r.records.first?.category, .run)
        XCTAssertEqual(r.records[1].category, .ride)
        XCTAssertEqual(r.records.first?.distanceKm, 10)
        XCTAssertEqual(r.state.after, QuackFormat.parseISO("2025-01-01T07:00:00Z")!.timeIntervalSince1970)
    }

    func testStravaCategories() {
        XCTAssertEqual(SportCategory.fromStrava("TrailRun"), .run)
        XCTAssertEqual(SportCategory.fromStrava("VirtualRide"), .ride)
        XCTAssertEqual(SportCategory.fromStrava("EBikeRide"), .other)
        XCTAssertEqual(SportCategory.fromStrava("AlpineSki"), .ski)
    }

    func testRedirect() {
        XCTAssertTrue(StravaConfig(clientID: "1", clientSecret: "2").authorizeURL.absoluteString.contains("quackrun"))
    }
}

final class WeatherTests: XCTestCase {
    func testDecode() throws {
        let json = #"{"hourly":{"time":["2026-06-10T10:00","2026-06-10T11:00"],"temperature_2m":[26.5,null],"precipitation":[0,0],"weather_code":[0,61]}}"#
        let w = try OpenMeteo.decode(Data(json.utf8), lat: 1, lon: 2, now: date(2026, 6, 10))
        XCTAssertEqual(w.hours.count, 1)
        XCTAssertEqual(w.at(date(2026, 6, 10, 11))?.temperature, 26.5)
        XCTAssertNil(w.at(date(2026, 6, 11, 11)))
    }
}
