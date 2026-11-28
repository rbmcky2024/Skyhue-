import Foundation
import CoreLocation
import BackgroundTasks
import UserNotifications
import WeatherKit

extension MinuteWeather {
    /// Rain intensity in mm/h (WeatherKit reports it as a speed in m/s).
    var intensityMMPerHour: Double {
        precipitationIntensity.converted(to: .metersPerSecond).value * 3_600_000
    }
}

/// Local notifications for severe-weather alerts and rain about to start.
///
/// There's no server: iOS wakes the app for a background refresh when it decides to
/// (typically every 15–30+ minutes, less often if the app is rarely opened), and we check then.
enum NotificationService {
    static let severeKey = "notify.severeAlerts"
    static let rainKey = "notify.rainSoon"
    static let refreshTaskID = "skyhue.weather-refresh"

    private static let seenAlertsKey = "notify.seenAlerts"
    private static let lastRainKey = "notify.lastRain"

    // MARK: Permission & scheduling

    /// iOS hides notifications while the app is on screen unless the app opts in. This does, so a
    /// test (or a real alert) fired while you're in Skyhue still shows as a banner.
    final class ForegroundDelegate: NSObject, UNUserNotificationCenterDelegate {
        func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
            completionHandler([.banner, .list, .sound])
        }
    }

    /// Kept alive here because `UNUserNotificationCenter.delegate` is a weak reference.
    static let foregroundDelegate = ForegroundDelegate()

    static func installDelegate() {
        UNUserNotificationCenter.current().delegate = foregroundDelegate
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Asks iOS for another background refresh. Safe to call repeatedly.
    static func scheduleRefresh() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: severeKey) || defaults.bool(forKey: rainKey) else { return }
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// Entry point for the background refresh task.
    static func handleRefresh() async {
        scheduleRefresh() // line up the next one first so a failure below doesn't end the chain
        await check(places: PlacesStore.loadSaved())
    }

    enum TestResult { case sent, denied }

    /// Sends a test notification a few seconds from now, asking for permission first if needed.
    static func sendTest() async -> TestResult {
        var status = await authorizationStatus()
        if status == .notDetermined {
            _ = await requestAuthorization()
            status = await authorizationStatus()
        }
        guard status == .authorized || status == .provisional || status == .ephemeral else { return .denied }

        await post(title: "Skyhue Weather notifications are on",
                   body: "You'll be told about severe weather and rain about to start.",
                   id: "test-\(UUID().uuidString)", delay: 3)
        return .sent
    }

    // MARK: Checks

    static func check(places: [SavedPlace]) async {
        let defaults = UserDefaults.standard
        let wantsAlerts = defaults.bool(forKey: severeKey)
        let wantsRain = defaults.bool(forKey: rainKey)
        guard wantsAlerts || wantsRain else { return }

        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard settings.authorizationStatus == .authorized else { return }

        let home = LocationManager.lastKnown()

        if wantsAlerts {
            var targets = places.map { (name: $0.name, location: $0.location) }
            if let home { targets.insert((home.name ?? "My Location", home.location), at: 0) }
            for target in targets { await checkAlerts(name: target.name, location: target.location) }
        }
        if wantsRain, let home {
            await checkRain(name: home.name ?? "My Location", location: home.location)
        }
    }

    private static func checkAlerts(name: String, location: CLLocation) async {
        guard let alerts = try? await WeatherService.shared.weather(for: location, including: .alerts) else { return }
        var seen = Set(UserDefaults.standard.stringArray(forKey: seenAlertsKey) ?? [])

        for alert in alerts where alert.severity == .moderate || alert.severity == .severe || alert.severity == .extreme {
            let key = "\(alert.detailsURL.absoluteString)|\(alert.summary)|\(name)"
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            await post(title: "\(alert.summary) · \(name)",
                       body: [alert.region, alert.source].compactMap { $0 }.joined(separator: " · "),
                       id: key, thread: name)
        }
        // Keep the dedupe list from growing without bound; old alerts expire anyway.
        UserDefaults.standard.set(Array(seen.suffix(200)), forKey: seenAlertsKey)
    }

    private static func checkRain(name: String, location: CLLocation) async {
        guard let minutes = try? await WeatherService.shared.weather(for: location, including: .minute)?.forecast,
              minutes.count > 1 else { return }

        let wet = minutes.indices.filter { minutes[$0].intensityMMPerHour > 0.1 }
        // Only "starting soon": it's dry now and wet within the hour.
        guard let first = wet.first, first > 0 else { return }

        // At most one rain notification per 90 minutes.
        let last = UserDefaults.standard.double(forKey: lastRainKey)
        guard Date().timeIntervalSince1970 - last > 90 * 60 else { return }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastRainKey)

        let types = Set(wet.map { minutes[$0].precipitation })
        let word = types == [.snow] ? "Snow" : types == [.rain] ? "Rain" : "Precipitation"
        await post(title: "\(word) starting soon",
                   body: "\(word) expected in about \(first) minute\(first == 1 ? "" : "s") at \(name).",
                   id: "rain-\(name)", thread: name)
    }

    private static func post(title: String, body: String, id: String, thread: String? = nil,
                             delay: TimeInterval? = nil) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        if let thread { content.threadIdentifier = thread }
        let trigger = delay.map { UNTimeIntervalNotificationTrigger(timeInterval: max($0, 1), repeats: false) }
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}
