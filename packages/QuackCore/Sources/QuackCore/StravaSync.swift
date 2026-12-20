import Foundation

/// Persistent Strava sync progress: survives restarts, so the first read
/// of a long history resumes where it stopped (rate limits).
public struct StravaSyncState: Codable, Equatable, Sendable {
    public var connected = false
    /// Newest activity start already read (epoch seconds, for `after=`).
    public var after: Double = 0
    /// Page being listed in the current pass.
    public var page = 1
    public var rate = RateLimitState()
    public var lastSync: Date?
    public var lastError: String?
    public var importedCount = 0
    /// true once the whole history has been read at least once.
    public var historyDone = false

    public init() {}

    enum CodingKeys: String, CodingKey { case connected, after, page, rate, lastSync, lastError, importedCount, historyDone }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        connected = c.value(.connected, false)
        after = c.value(.after, 0)
        page = c.value(.page, 1)
        rate = c.value(.rate, RateLimitState())
        lastSync = c.value(.lastSync, nil)
        lastError = c.value(.lastError, nil)
        importedCount = c.value(.importedCount, 0)
        historyDone = c.value(.historyDone, false)
    }

    /// Device state, not user data: cleared in backups.
    public var forBackup: StravaSyncState {
        var s = self
        s.rate = RateLimitState()
        s.lastError = nil
        return s
    }
}

/// The fields of `/athlete/activities` that are used.
public struct StravaSummary: Codable, Equatable, Sendable, Identifiable {
    public var id: Int64
    public var name: String?
    public var sport_type: String?
    public var type: String?
    public var start_date: String
    public var distance: Double?
    public var moving_time: Double?
    public var elapsed_time: Double?
    public var start_latlng: [Double]?

    public init(id: Int64, name: String?, sport_type: String?, start_date: String, distance: Double?, elapsed_time: Double?, start_latlng: [Double]? = nil) {
        self.id = id
        self.name = name
        self.sport_type = sport_type
        self.start_date = start_date
        self.distance = distance
        self.elapsed_time = elapsed_time
        self.start_latlng = start_latlng
    }

    public var startDate: Date? { QuackFormat.parseISO(start_date) }

    public var record: ActivityRecord? {
        guard let start = startDate else { return nil }
        let dur = elapsed_time ?? moving_time ?? 0
        let ll = (start_latlng?.count == 2) ? start_latlng : nil
        return ActivityRecord(id: "strava:\(id)", source: .strava, name: name ?? "", category: .fromStrava(sport_type ?? type ?? ""),
                              start: start, end: start.addingTimeInterval(dur), distanceKm: (distance ?? 0) / 1000,
                              lat: ll?[0], lon: ll?[1])
    }
}

/// Reads the activity list (no streams: only distance and time are needed,
/// 200 activities per request). The first time it reads the whole history,
/// then only what's new. Stops cleanly at the rate limit and resumes from
/// the saved state.
public enum StravaActivitySync {
    public struct Result: Sendable {
        public var state: StravaSyncState
        public var records: [ActivityRecord]
        public var tokens: StravaTokens?
    }

    public static let pageSize = 200

    public static func run(client: StravaClient, state initial: StravaSyncState, now: @Sendable () -> Date = { Date() },
                           maxRequests: Int = .max) async -> Result {
        var state = initial
        state.lastError = nil
        var records: [ActivityRecord] = []
        var requests = 0
        let before = await client.currentTokens
        var newest = state.after
        do {
            while requests < maxRequests {
                let res = try await client.get("/athlete/activities", query: [
                    "after": String(Int(state.after)), "per_page": String(pageSize), "page": String(state.page)
                ], state: &state, now: now())
                requests += 1
                let list = (try? JSONDecoder().decode([StravaSummary].self, from: res.body)) ?? []
                for s in list {
                    guard let r = s.record else { continue }
                    records.append(r)
                    newest = max(newest, r.start.timeIntervalSince1970)
                }
                if list.count < pageSize {
                    // Pass completed: next time only newer activities.
                    state.page = 1
                    state.after = newest
                    state.historyDone = true
                    state.lastSync = now()
                    break
                }
                state.page += 1
            }
        } catch let e as StravaError {
            state.lastError = e.errorDescription
            if case .unauthorized = e { state.connected = false }
        } catch {
            state.lastError = error.localizedDescription
        }
        state.importedCount += records.count
        let after = await client.currentTokens
        return Result(state: state, records: records, tokens: after != before ? after : nil)
    }
}
