import CoreLocation
import Foundation
import HealthKit
import Security
import UIKit
import QuackCore

// MARK: - Keychain (Strava tokens and credentials, never in backups)

enum Keychain {
    static let service = "com.garoth93.quackrun"

    static func set(_ data: Data?, for key: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key]
        SecItemDelete(q as CFDictionary)
        guard let data else { return }
        var add = q
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ key: String) -> Data? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: key, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }

    static func string(_ key: String) -> String? { get(key).map { String(decoding: $0, as: UTF8.self) } }
    static func setString(_ s: String?, for key: String) { set(s.map { Data($0.utf8) }, for: key) }
}

enum StravaCredentials {
    /// Typed in Settings (Keychain) first, then the build configuration
    /// (optional repository secrets injected by CI).
    static var config: StravaConfig {
        let info = Bundle.main.infoDictionary ?? [:]
        let id = Keychain.string("strava.clientID")?.nonEmpty ?? (info["StravaClientID"] as? String ?? "")
        let secret = Keychain.string("strava.clientSecret")?.nonEmpty ?? (info["StravaClientSecret"] as? String ?? "")
        return StravaConfig(clientID: id, clientSecret: secret)
    }

    static var fromBuild: Bool {
        let info = Bundle.main.infoDictionary ?? [:]
        return StravaConfig(clientID: info["StravaClientID"] as? String ?? "", clientSecret: info["StravaClientSecret"] as? String ?? "").isComplete
    }

    static var tokens: StravaTokens? {
        get { Keychain.get("strava.tokens").flatMap { try? JSONDecoder().decode(StravaTokens.self, from: $0) } }
        set { Keychain.set(newValue.flatMap { try? JSONEncoder().encode($0) }, for: "strava.tokens") }
    }
}

extension String {
    var nonEmpty: String? {
        let t = trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}

// MARK: - Network

struct URLSessionTransport: HTTPTransport {
    func send(_ request: URLRequest) async throws -> HTTPResponse {
        var r = request
        r.timeoutInterval = 30
        let (data, resp) = try await URLSession.shared.data(for: r)
        let http = resp as? HTTPURLResponse
        var headers: [String: String] = [:]
        for (k, v) in http?.allHeaderFields ?? [:] { headers["\(k)"] = "\(v)" }
        return HTTPResponse(status: http?.statusCode ?? 0, headers: headers, body: data)
    }
}

enum WeatherService {
    static func fetch(lat: Double, lon: Double) async throws -> WeatherSnapshot {
        var r = URLRequest(url: OpenMeteo.forecastURL(lat: lat, lon: lon))
        r.timeoutInterval = 20
        let (data, resp) = try await URLSession.shared.data(for: r)
        if let h = resp as? HTTPURLResponse, !(200..<300).contains(h.statusCode) { throw URLError(.badServerResponse) }
        return try OpenMeteo.decode(data, lat: lat, lon: lon)
    }
}

// MARK: - Apple Health (fallback when Strava isn't available)

enum HealthService {
    static let store = HKHealthStore()

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    static func requestAuthorization() async throws {
        try await store.requestAuthorization(toShare: [], read: [HKObjectType.workoutType(),
                                                                  HKQuantityType(.distanceWalkingRunning),
                                                                  HKQuantityType(.distanceCycling)])
    }

    static func category(_ t: HKWorkoutActivityType) -> SportCategory {
        switch t {
        case .running: return .run
        case .cycling, .handCycling: return .ride
        case .walking: return .walk
        case .hiking: return .hike
        case .swimming: return .swim
        case .downhillSkiing, .crossCountrySkiing, .snowboarding: return .ski
        default: return .other
        }
    }

    /// Workouts ending after `since` (nil = whole history).
    static func workouts(since: Date?) async throws -> [ActivityRecord] {
        let predicate = since.map { HKQuery.predicateForSamples(withStart: $0, end: nil) }
        let query = HKSampleQueryDescriptor(predicates: [.workout(predicate)],
                                            sortDescriptors: [SortDescriptor(\.endDate, order: .forward)])
        let results = try await query.result(for: store)
        return results.map { w in
            let cat = category(w.workoutActivityType)
            let type: HKQuantityType = cat == .ride ? HKQuantityType(.distanceCycling) : HKQuantityType(.distanceWalkingRunning)
            let meters = w.statistics(for: type)?.sumQuantity()?.doubleValue(for: .meter())
                ?? w.totalDistance?.doubleValue(for: .meter()) ?? 0
            return ActivityRecord(id: "health:\(w.uuid.uuidString)", source: .health, name: cat.label, category: cat,
                                  start: w.startDate, end: w.endDate, distanceKm: meters / 1000)
        }
    }
}

// MARK: - Location (weather position, asked only on request)

@MainActor
final class LocationService: NSObject, CLLocationManagerDelegate {
    static let shared = LocationService()
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation?, Never>?

    func current() async -> CLLocation? {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        return await withCheckedContinuation { c in
            continuation?.resume(returning: nil)
            continuation = c
            switch manager.authorizationStatus {
            case .notDetermined: manager.requestWhenInUseAuthorization()
            case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
            default: finish(nil)
            }
        }
    }

    static func placeName(lat: Double, lon: Double) async -> String? {
        let marks = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: lat, longitude: lon))
        return marks?.first?.locality ?? marks?.first?.name
    }

    private func finish(_ l: CLLocation?) {
        continuation?.resume(returning: l)
        continuation = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard self.continuation != nil else { return }
            switch status {
            case .authorizedWhenInUse, .authorizedAlways: self.manager.requestLocation()
            case .notDetermined: break
            default: self.finish(nil)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let l = locations.last
        Task { @MainActor in self.finish(l) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }
}

/// Keeps the app alive a few seconds while finishing work in the background.
@MainActor
enum BackgroundWork {
    private final class Token { var id: UIBackgroundTaskIdentifier = .invalid }

    static func run(_ name: String, _ work: @escaping @MainActor () async -> Void) {
        let token = Token()
        token.id = UIApplication.shared.beginBackgroundTask(withName: name) {
            UIApplication.shared.endBackgroundTask(token.id)
            token.id = .invalid
        }
        Task { @MainActor in
            await work()
            if token.id != .invalid {
                UIApplication.shared.endBackgroundTask(token.id)
                token.id = .invalid
            }
        }
    }
}
