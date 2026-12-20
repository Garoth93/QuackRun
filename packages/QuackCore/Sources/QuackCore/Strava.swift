import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Client id / secret come from configuration (build settings injected by
/// CI from repository secrets, or typed in Settings and kept in the
/// Keychain), never from the source code.
public struct StravaConfig: Equatable, Sendable {
    public var clientID: String
    public var clientSecret: String
    public var redirectURI: String

    public init(clientID: String, clientSecret: String, redirectURI: String = "quackrun://localhost/strava") {
        self.clientID = clientID
        self.clientSecret = clientSecret
        self.redirectURI = redirectURI
    }

    public var isComplete: Bool {
        !clientID.trimmingCharacters(in: .whitespaces).isEmpty && !clientSecret.trimmingCharacters(in: .whitespaces).isEmpty
            && !clientID.hasPrefix("$(")
    }

    public var authorizeURL: URL {
        var c = URLComponents(string: "https://www.strava.com/oauth/mobile/authorize")!
        c.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "approval_prompt", value: "auto"),
            URLQueryItem(name: "scope", value: "read,activity:read_all")
        ]
        return c.url!
    }

    /// Extracts the `code` from the OAuth callback.
    public static func code(fromCallback url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "code" }?.value
    }
}

public struct StravaTokens: Codable, Equatable, Sendable {
    public var accessToken: String
    public var refreshToken: String
    public var expiresAt: Date
    public var athleteName: String?

    public init(accessToken: String, refreshToken: String, expiresAt: Date, athleteName: String? = nil) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.athleteName = athleteName
    }

    /// Refresh one minute before expiry.
    public func needsRefresh(now: Date = Date()) -> Bool { expiresAt.timeIntervalSince(now) < 60 }

    struct Response: Decodable {
        var access_token: String
        var refresh_token: String
        var expires_at: Double
        var athlete: Athlete?
        struct Athlete: Decodable { var firstname: String?; var lastname: String? }
    }

    public static func decode(_ data: Data, previous: StravaTokens? = nil) throws -> StravaTokens {
        let r = try JSONDecoder().decode(Response.self, from: data)
        let name = [r.athlete?.firstname, r.athlete?.lastname].compactMap { $0 }.joined(separator: " ")
        return StravaTokens(accessToken: r.access_token, refreshToken: r.refresh_token,
                            expiresAt: Date(timeIntervalSince1970: r.expires_at),
                            athleteName: name.isEmpty ? previous?.athleteName : name)
    }
}

/// Strava's limits: requests per 15 minutes and per day. Windows reset at
/// :00/:15/:30/:45 and at midnight UTC.
public struct RateLimitState: Codable, Equatable, Sendable {
    public var shortLimit = 100
    public var dailyLimit = 1000
    public var shortUsage = 0
    public var dailyUsage = 0
    public var updatedAt: Date?
    /// When the client may try again after hitting a limit.
    public var blockedUntil: Date?

    public init() {}

    /// Reads `X-RateLimit-*` or (preferred, read endpoints) `X-ReadRateLimit-*`.
    public mutating func update(headers: [String: String], now: Date = Date()) {
        let h = Dictionary(uniqueKeysWithValues: headers.map { ($0.key.lowercased(), $0.value) })
        let limit = h["x-readratelimit-limit"] ?? h["x-ratelimit-limit"]
        let usage = h["x-readratelimit-usage"] ?? h["x-ratelimit-usage"]
        if let l = limit?.split(separator: ",").compactMap({ Int($0.trimmingCharacters(in: .whitespaces)) }), l.count == 2 {
            shortLimit = l[0]; dailyLimit = l[1]
        }
        if let u = usage?.split(separator: ",").compactMap({ Int($0.trimmingCharacters(in: .whitespaces)) }), u.count == 2 {
            shortUsage = u[0]; dailyUsage = u[1]
            updatedAt = now
        }
    }

    public static func nextQuarterHour(after d: Date) -> Date {
        let t = d.timeIntervalSince1970
        return Date(timeIntervalSince1970: (floor(t / 900) + 1) * 900 + 5)
    }

    public static func nextUTCMidnight(after d: Date) -> Date {
        let t = d.timeIntervalSince1970
        return Date(timeIntervalSince1970: (floor(t / 86_400) + 1) * 86_400 + 5)
    }

    /// Usage as known now (counters roll over at window boundaries).
    func effective(now: Date) -> (short: Int, daily: Int) {
        guard let u = updatedAt else { return (0, 0) }
        let s = Self.nextQuarterHour(after: u) <= now ? 0 : shortUsage
        let d = Self.nextUTCMidnight(after: u) <= now ? 0 : dailyUsage
        return (s, d)
    }

    /// nil = go ahead; otherwise wait until that date. Keeps a small
    /// reserve so the user's other apps aren't starved.
    public func waitUntil(now: Date = Date(), reserve: Int = 5) -> Date? {
        if let b = blockedUntil, b > now { return b }
        let e = effective(now: now)
        if e.daily >= dailyLimit - reserve { return Self.nextUTCMidnight(after: now) }
        if e.short >= shortLimit - reserve { return Self.nextQuarterHour(after: now) }
        return nil
    }

    /// After HTTP 429.
    public mutating func hitLimit(now: Date = Date()) {
        let e = effective(now: now)
        blockedUntil = e.daily >= dailyLimit - 1 ? Self.nextUTCMidnight(after: now) : Self.nextQuarterHour(after: now)
    }
}

// MARK: - Transport and sync engine

public struct HTTPResponse: Sendable {
    public var status: Int
    public var headers: [String: String]
    public var body: Data

    public init(status: Int, headers: [String: String], body: Data) {
        self.status = status
        self.headers = headers
        self.body = body
    }
}

/// Network access is behind a protocol: URLSession in the app, fakes in tests.
public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> HTTPResponse
}

public enum StravaError: Error, Equatable, LocalizedError {
    case notConfigured
    case notConnected
    case rateLimited(until: Date)
    case unauthorized
    case http(Int)

    public var errorDescription: String? {
        switch self {
        case .notConfigured: return "Inserisci Client ID e Client Secret di Strava nelle impostazioni."
        case .notConnected: return "Collega l'account Strava."
        case .rateLimited(let d): return "Limite di richieste Strava raggiunto: riprendo alle \(QuackFormat.time(d))."
        case .unauthorized: return "Autorizzazione Strava scaduta: ricollega l'account."
        case .http(let c): return "Errore Strava (HTTP \(c))."
        }
    }
}

public actor StravaClient {
    public let config: StravaConfig
    private let transport: HTTPTransport
    private var tokens: StravaTokens?
    private let base = "https://www.strava.com/api/v3"

    public init(config: StravaConfig, tokens: StravaTokens?, transport: HTTPTransport) {
        self.config = config
        self.tokens = tokens
        self.transport = transport
    }

    public var currentTokens: StravaTokens? { tokens }

    func form(_ url: String, _ items: [String: String]) -> URLRequest {
        var r = URLRequest(url: URL(string: url)!)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var c = URLComponents()
        c.queryItems = items.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        r.httpBody = Data((c.percentEncodedQuery ?? "").utf8)
        return r
    }

    public func exchange(code: String) async throws -> StravaTokens {
        guard config.isComplete else { throw StravaError.notConfigured }
        let res = try await transport.send(form("https://www.strava.com/oauth/token", [
            "client_id": config.clientID, "client_secret": config.clientSecret, "code": code, "grant_type": "authorization_code"
        ]))
        guard res.status == 200 else { throw res.status == 401 ? StravaError.unauthorized : StravaError.http(res.status) }
        let t = try StravaTokens.decode(res.body)
        tokens = t
        return t
    }

    /// Returns a valid access token, refreshing it if needed.
    public func validTokens(now: Date = Date()) async throws -> (StravaTokens, refreshed: Bool) {
        guard let t = tokens else { throw StravaError.notConnected }
        guard t.needsRefresh(now: now) else { return (t, false) }
        guard config.isComplete else { throw StravaError.notConfigured }
        let res = try await transport.send(form("https://www.strava.com/oauth/token", [
            "client_id": config.clientID, "client_secret": config.clientSecret,
            "grant_type": "refresh_token", "refresh_token": t.refreshToken
        ]))
        guard res.status == 200 else { throw res.status == 400 || res.status == 401 ? StravaError.unauthorized : StravaError.http(res.status) }
        let n = try StravaTokens.decode(res.body, previous: t)
        tokens = n
        return (n, true)
    }

    public func get(_ path: String, query: [String: String], state: inout StravaSyncState, now: Date = Date()) async throws -> HTTPResponse {
        if let wait = state.rate.waitUntil(now: now) { throw StravaError.rateLimited(until: wait) }
        let (t, _) = try await validTokens(now: now)
        var c = URLComponents(string: base + path)!
        c.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        var r = URLRequest(url: c.url!)
        r.setValue("Bearer \(t.accessToken)", forHTTPHeaderField: "Authorization")
        let res = try await transport.send(r)
        state.rate.update(headers: res.headers, now: now)
        switch res.status {
        case 200: return res
        case 429:
            state.rate.hitLimit(now: now)
            throw StravaError.rateLimited(until: state.rate.blockedUntil ?? RateLimitState.nextQuarterHour(after: now))
        case 401: throw StravaError.unauthorized
        default: throw StravaError.http(res.status)
        }
    }
}


