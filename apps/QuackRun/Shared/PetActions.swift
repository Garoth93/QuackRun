import AppIntents
import Foundation
import UserNotifications
import WidgetKit
import QuackCore

/// Shared by the app and the widget buttons: change the data, refresh the
/// widgets and the hunger notifications.
enum PetActions {
    static let widgetKind = "QuackRunPet"

    @discardableResult
    static func feed(now: Date = Date()) -> AppData {
        let data = SharedStore.update { PetEngine.feed(&$0, now: now) }
        afterChange(data)
        return data
    }

    @discardableResult
    static func cuddle(now: Date = Date()) -> AppData {
        let data = SharedStore.update { PetEngine.cuddle(&$0, now: now) }
        afterChange(data)
        return data
    }

    static func afterChange(_ data: AppData) {
        WidgetCenter.shared.reloadAllTimelines()
        HungerNotifier.reschedule(data)
    }
}

/// Local "I'm hungry" notifications of the active creature.
enum HungerNotifier {
    static let ids = ["hunger-hungry", "hunger-sad"]

    static func reschedule(_ data: AppData, now: Date = Date()) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        guard data.settings.notifications else { return }
        for n in PetEngine.hungerNotifications(data: data, now: now) {
            let content = UNMutableNotificationContent()
            content.title = n.title
            content.body = n.body
            content.sound = .default
            content.threadIdentifier = "hunger"
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: n.date)
            center.add(UNNotificationRequest(identifier: n.id, content: content,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }
    }

    static func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .denied: return false
        default: return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
    }
}

// MARK: - Widget buttons (run without opening the app)

struct FeedPetIntent: AppIntent {
    static var title: LocalizedStringResource = "Dai da mangiare"
    static var description = IntentDescription("Dà un pasto alla creatura attiva.")
    static var openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        PetActions.feed()
        return .result()
    }
}

struct CuddlePetIntent: AppIntent {
    static var title: LocalizedStringResource = "Coccola"
    static var description = IntentDescription("Coccola la creatura attiva: un cuore in più per 24 ore.")
    static var openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        PetActions.cuddle()
        return .result()
    }
}
