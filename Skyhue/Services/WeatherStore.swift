import Foundation
import CoreLocation
import Observation
import WeatherKit

/// What the weather is doing right now when the minute-by-minute forecast disagrees with the
/// "current conditions" label (which often still says Cloudy while light rain has already started).
struct LiveCondition {
    let symbol: String
    let text: String
    /// How it reads in a sentence, e.g. "raining".
    let phrase: String
}

/// Long-term average high/low for today's date at this location.
struct DayAverages {
    let high: Measurement<UnitTemperature>
    let low: Measurement<UnitTemperature>
}

struct WeatherSnapshot {
    let current: CurrentWeather
    let hourly: [HourWeather]
    /// Hourly data from yesterday through the 10-day horizon; backs the full-day detail charts.
    let hourlyAll: [HourWeather]
    /// Minute-by-minute precipitation for the next hour (empty where WeatherKit doesn't support it).
    let minutes: [MinuteWeather]
    let daily: [DayWeather]
    /// Yesterday's observed day, for the "today vs yesterday" comparison (nil if unavailable).
    let yesterday: DayWeather?
    /// nil where WeatherKit has no statistics (or before iOS 18).
    let averages: DayAverages?
    let alerts: [WeatherAlert]
    let fetchedAt: Date

    /// Set when the minute forecast says it's raining or snowing right now but the current-conditions
    /// label doesn't say so. Apple's Weather app does the same blend.
    var liveCondition: LiveCondition? {
        let already = SkyTheme(symbolName: current.symbolName)
        guard already != .rain, already != .storm, already != .snow else { return nil }

        // The minutes around right now (the forecast was fetched a little while ago).
        let now = Date()
        let around = minutes.filter { $0.date >= now.addingTimeInterval(-90) }.prefix(3)
        guard let wettest = around.max(by: { $0.intensityMMPerHour < $1.intensityMMPerHour }),
              wettest.intensityMMPerHour > 0.1 else { return nil }

        if wettest.precipitation == .snow {
            return LiveCondition(symbol: "cloud.snow", text: "Snow", phrase: "snowing")
        }
        if wettest.intensityMMPerHour < 0.5 {
            return LiveCondition(symbol: "cloud.drizzle", text: "Drizzle", phrase: "drizzling")
        }
        return LiveCondition(symbol: "cloud.rain", text: "Rain", phrase: "raining")
    }

    /// The icon and sky for right now, with the live rain/snow blended in.
    var displaySymbolName: String { liveCondition?.symbol ?? current.symbolName }
    /// The condition label for right now, with the live rain/snow blended in.
    var displayConditionText: String { liveCondition?.text ?? current.condition.description }
}

/// Fetches and caches WeatherKit data per page.
@MainActor
@Observable
final class WeatherStore {
    enum LoadState {
        case loading
        case loaded(WeatherSnapshot)
        case failed(String)
    }

    private(set) var states: [String: LoadState] = [:]
    private(set) var attribution: WeatherAttribution?

    @ObservationIgnored private var lastLocation: [String: CLLocation] = [:]
    @ObservationIgnored private var inFlight: Set<String> = []

    /// How long cached weather is considered fresh. Short, so opening the app shortly after the weather
    /// changes shows the change, but long enough that flicking between cities doesn't re-download.
    private let freshness: TimeInterval = 2 * 60

    func snapshot(for key: String) -> WeatherSnapshot? {
        if case .loaded(let snap) = states[key] { return snap }
        return nil
    }

    func refresh(key: String, location: CLLocation, force: Bool = false) async {
        if !force, let snap = snapshot(for: key),
           Date().timeIntervalSince(snap.fetchedAt) < freshness,
           let last = lastLocation[key], last.distance(from: location) < 1_000 {
            return
        }
        // A refresh that's already running does the work; wait for it rather than silently doing nothing
        // (so pull-to-refresh doesn't snap shut before the new weather arrives).
        if inFlight.contains(key) {
            while inFlight.contains(key) { try? await Task.sleep(for: .milliseconds(200)) }
            return
        }
        inFlight.insert(key)
        defer { inFlight.remove(key) }

        if states[key] == nil { states[key] = .loading }

        do {
            // The essentials first, so the screen fills in quickly; one retry rides out a flaky request.
            let (current, hourly, daily, alerts): (CurrentWeather, Forecast<HourWeather>, Forecast<DayWeather>, [WeatherAlert]?)
            do {
                (current, hourly, daily, alerts) = try await WeatherService.shared.weather(
                    for: location, including: .current, .hourly, .daily, .alerts)
            } catch {
                try await Task.sleep(for: .seconds(1))
                (current, hourly, daily, alerts) = try await WeatherService.shared.weather(
                    for: location, including: .current, .hourly, .daily, .alerts)
            }
            let start = Date().addingTimeInterval(-3_600)
            let hours = Array(hourly.forecast.filter { $0.date >= start }.prefix(25))
            let days = Array(daily.forecast.prefix(10))

            func build(extended: [HourWeather]?, minutes: [MinuteWeather], yesterday: DayWeather?,
                       averages: DayAverages?) -> WeatherSnapshot {
                WeatherSnapshot(current: current, hourly: hours, hourlyAll: extended ?? hourly.forecast,
                                minutes: minutes, daily: days, yesterday: yesterday, averages: averages,
                                alerts: alerts ?? [], fetchedAt: Date())
            }
            // Show the forecast now, with the extras blank for the moment.
            states[key] = .loaded(build(extended: nil, minutes: [], yesterday: nil, averages: nil))
            lastLocation[key] = location

            // Optional extras for the detail screens; a failure here must not fail the main load.
            let now = Date()
            async let extendedHourly = try? WeatherService.shared.weather(
                for: location,
                including: .hourly(startDate: now.addingTimeInterval(-86_400),
                                   endDate: now.addingTimeInterval(10 * 86_400)))
            async let nextHour = try? WeatherService.shared.weather(for: location, including: .minute)
            async let dayAverages = Self.fetchAverages(for: location)
            async let recentDays = try? WeatherService.shared.weather(
                for: location, including: .daily(startDate: now.addingTimeInterval(-2 * 86_400), endDate: now))

            let full = build(
                extended: await extendedHourly?.forecast,
                minutes: await nextHour?.forecast ?? [],
                yesterday: await recentDays?.forecast.last { $0.date < (days.first?.date ?? now) },
                averages: await dayAverages)
            states[key] = .loaded(full)
            // Leave this forecast for the widget, which falls back to it if its own request is refused.
            WidgetSync.publishReport(key: key, snapshot: full)
        } catch {
            // Keep showing old data if we have it; otherwise surface the error.
            if snapshot(for: key) == nil {
                states[key] = .failed(Self.message(for: error))
            }
        }

        if attribution == nil {
            attribution = try? await WeatherService.shared.attribution
        }
    }

    /// Historical average high/low for today's date. Failures just mean no Averages tile.
    nonisolated private static func fetchAverages(for location: CLLocation) async -> DayAverages? {
        guard #available(iOS 18, *) else { return nil }
        let today = DateInterval(start: Date(), duration: 3_600)
        guard let stats = try? await WeatherService.shared.dailyStatistics(
                for: location, forDaysIn: today, including: .temperature),
              let day = stats.days.first else { return nil }
        return DayAverages(high: day.averageHighTemperature, low: day.averageLowTemperature)
    }

    private static func message(for error: Error) -> String {
        let text = error.localizedDescription
        if text.localizedCaseInsensitiveContains("auth") || text.contains("WDSJWTAuthenticator") {
            return "Weather service isn't set up yet. Make sure WeatherKit is enabled for this app's ID in your Apple Developer account."
        }
        return "Couldn't load the weather. Check your connection and try again."
    }
}
