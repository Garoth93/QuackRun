import BackgroundTasks
import Foundation
import SwiftUI
import WidgetKit
import QuackCore

/// App state. The source of truth is the file in the App Group
/// (`SharedStore`): every change is a read-modify-write of it, so the
/// widget buttons and the app never lose each other's changes.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()
    static let syncTaskID = "com.garoth93.quackrun.sync"

    private(set) var data: AppData
    private(set) var syncing = false
    private(set) var syncProgress: String?
    var toast: String?
    var errorMessage: String?
    /// Changes at every feed/cuddle: the home screen animates.
    private(set) var reaction: Reaction?
    var selectedTab: AppTab = .home

    enum AppTab: Hashable { case home, stats, gallery, settings }

    struct Reaction: Equatable {
        enum Kind { case feed, cuddle }
        var kind: Kind
        var id = UUID()
    }

    private init() {
        data = SharedStore.update { PetEngine.recompute(&$0, now: Date()) }
    }

    var species: Species { data.activeSpecies }

    func status(at now: Date = Date(), phraseOffset: Int = 0) -> PetStatus {
        PetEngine.status(data: data, now: now, phraseOffset: phraseOffset)
    }

    var activeState: SpeciesState? { data.species[data.activeSpeciesID] }

    // MARK: Changes

    func mutate(_ change: (inout AppData) -> Void) {
        data = SharedStore.update(change)
        afterChange()
    }

    private func afterChange() {
        PetActions.afterChange(data)
        CloudBackupService.shared.schedule()
    }

    /// Picks up changes made by the widget buttons.
    func reload() {
        let fresh = SharedStore.load()
        if fresh != data { data = fresh }
    }

    func feed() {
        data = PetActions.feed()
        reaction = Reaction(kind: .feed)
        CloudBackupService.shared.schedule()
    }

    func cuddle() {
        data = PetActions.cuddle()
        reaction = Reaction(kind: .cuddle)
        CloudBackupService.shared.schedule()
    }

    func setActiveSpecies(_ id: String) {
        mutate {
            $0.activeSpeciesID = id
            PetEngine.recompute(&$0, now: Date())
        }
    }

    func rename(_ name: String) {
        mutate { $0.species[$0.activeSpeciesID]?.petName = name.nonEmpty }
    }

    func setManualLevel(_ level: Int?) {
        mutate { $0.species[$0.activeSpeciesID]?.manualLevel = level }
    }

    func markCelebrated(_ level: Int) {
        mutate { $0.species[$0.activeSpeciesID]?.celebratedLevel = level }
    }

    func setSource(_ s: DataSource) {
        mutate {
            $0.settings.source = s
            PetEngine.recompute(&$0, now: Date())
        }
        Task { await syncNow() }
    }

    func restore(_ file: BackupFile) {
        var d = file.data
        // Tokens aren't in the backup: Strava must be connected again.
        d.strava.connected = d.strava.connected && StravaCredentials.tokens != nil
        PetEngine.recompute(&d, now: Date())
        SharedStore.replace(with: d)
        data = SharedStore.load()
        PetActions.afterChange(data)
    }

    func show(_ message: String) {
        toast = message
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            if toast == message { toast = nil }
        }
    }

    // MARK: Lifecycle

    func becameActive() {
        reload()
        mutate { PetEngine.recompute(&$0, now: Date()) }
        Task { await refreshAll(force: false) }
    }

    func enteredBackground() {
        scheduleBackgroundRefresh()
        BackgroundWork.run("backup") { _ = await CloudBackupService.shared.backup(force: false) }
    }

    func refreshAll(force: Bool) async {
        let last = data.settings.source == .strava ? data.strava.lastSync : data.health.lastSync
        if force || last == nil || Date().timeIntervalSince(last!) > 10 * 60 {
            await syncNow()
        }
        await refreshWeather(force: force)
    }

    // MARK: Sync

    func syncNow() async {
        switch data.settings.source {
        case .strava: await syncStrava()
        case .health: await syncHealth()
        }
    }

    var stravaConfigured: Bool { StravaCredentials.config.isComplete }
    var stravaAthlete: String? { StravaCredentials.tokens?.athleteName }

    func syncStrava(maxRequests: Int = .max) async {
        guard data.strava.connected, stravaConfigured, StravaCredentials.tokens != nil, !syncing else { return }
        syncing = true
        syncProgress = data.strava.historyDone ? "Cerco nuovi allenamenti…" : "Leggo lo storico di Strava…"
        defer { syncing = false; syncProgress = nil }
        let client = StravaClient(config: StravaCredentials.config, tokens: StravaCredentials.tokens, transport: URLSessionTransport())
        let result = await StravaActivitySync.run(client: client, state: data.strava, maxRequests: maxRequests)
        if let t = result.tokens { StravaCredentials.tokens = t }
        mutate {
            $0.strava = result.state
            $0.upsert(result.records)
            PetEngine.recompute(&$0, now: Date())
        }
        if !result.records.isEmpty { show("\(result.records.count) allenamenti letti da Strava") }
    }

    func connectStrava(code: String) async {
        let client = StravaClient(config: StravaCredentials.config, tokens: nil, transport: URLSessionTransport())
        do {
            let tokens = try await client.exchange(code: code)
            StravaCredentials.tokens = tokens
            mutate {
                $0.strava.connected = true
                $0.strava.lastError = nil
                $0.settings.source = .strava
            }
            show("Strava collegato")
            _ = await HungerNotifier.requestAuthorization()
            await syncStrava()
            await refreshWeather(force: true)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    func disconnectStrava() {
        StravaCredentials.tokens = nil
        mutate { $0.strava.connected = false }
    }

    /// Reads the whole history again (e.g. after deleting activities).
    func rereadStravaHistory() async {
        mutate {
            $0.strava.after = 0
            $0.strava.page = 1
            $0.strava.historyDone = false
            $0.activities.removeAll { $0.source == .strava }
        }
        await syncStrava()
    }

    func connectHealth() async {
        guard HealthService.isAvailable else {
            errorMessage = "Salute non è disponibile su questo dispositivo."
            return
        }
        do {
            try await HealthService.requestAuthorization()
            mutate {
                $0.health.authorized = true
                $0.settings.source = .health
            }
            _ = await HungerNotifier.requestAuthorization()
            await syncHealth()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func syncHealth() async {
        guard data.health.authorized, HealthService.isAvailable, !syncing else { return }
        syncing = true
        syncProgress = "Leggo gli allenamenti da Salute…"
        defer { syncing = false; syncProgress = nil }
        // A week of overlap: workouts saved late by other apps.
        let since = data.activities.filter { $0.source == .health }.map(\.end).max()?.addingTimeInterval(-7 * 86_400)
        do {
            let records = try await HealthService.workouts(since: since)
            mutate {
                $0.upsert(records)
                $0.health.lastSync = Date()
                $0.health.lastError = nil
                PetEngine.recompute(&$0, now: Date())
            }
        } catch {
            mutate { $0.health.lastError = error.localizedDescription }
        }
    }

    // MARK: Weather

    /// Weather position: chosen in Settings, else the start of the latest
    /// activity with GPS.
    var weatherCoordinate: (lat: Double, lon: Double)? {
        if let lat = data.settings.weatherLat, let lon = data.settings.weatherLon { return (lat, lon) }
        if let a = data.activities.last(where: { $0.lat != nil && $0.lon != nil }) { return (a.lat!, a.lon!) }
        return nil
    }

    func refreshWeather(force: Bool) async {
        guard let c = weatherCoordinate else { return }
        if !force, let w = data.weather, Date().timeIntervalSince(w.fetchedAt) < 60 * 60,
           abs(w.lat - c.lat) < 0.05, abs(w.lon - c.lon) < 0.05 { return }
        guard let snap = try? await WeatherService.fetch(lat: c.lat, lon: c.lon) else { return }
        mutate { $0.weather = snap }
    }

    func useCurrentLocationForWeather() async {
        guard let loc = await LocationService.shared.current() else {
            errorMessage = "Posizione non disponibile: controlla i permessi in Impostazioni › Privacy › Localizzazione."
            return
        }
        let lat = loc.coordinate.latitude, lon = loc.coordinate.longitude
        let place = await LocationService.placeName(lat: lat, lon: lon)
        mutate {
            $0.settings.weatherLat = lat
            $0.settings.weatherLon = lon
            $0.settings.weatherPlace = place
        }
        await refreshWeather(force: true)
    }

    func useLatestActivityForWeather() async {
        mutate {
            $0.settings.weatherLat = nil
            $0.settings.weatherLon = nil
            $0.settings.weatherPlace = nil
        }
        await refreshWeather(force: true)
    }

    // MARK: Background

    func scheduleBackgroundRefresh() {
        let req = BGAppRefreshTaskRequest(identifier: Self.syncTaskID)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60)
        try? BGTaskScheduler.shared.submit(req)
    }

    /// Background refresh: new workouts, weather, widget, notifications, backup.
    func runBackgroundSync() async {
        scheduleBackgroundRefresh()
        reload()
        switch data.settings.source {
        case .strava: await syncStrava(maxRequests: 10)
        case .health: await syncHealth()
        }
        await refreshWeather(force: false)
        mutate { PetEngine.recompute(&$0, now: Date()) }
        WidgetCenter.shared.reloadAllTimelines()
        _ = await CloudBackupService.shared.backup(force: false)
    }
}
