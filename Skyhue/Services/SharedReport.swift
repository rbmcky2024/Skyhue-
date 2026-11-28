import Foundation
import WeatherKit
import WidgetKit

/// A ready-to-show forecast the app leaves in the shared App Group folder for the widget.
///
/// The widget normally fetches its own weather, but Apple checks WeatherKit per App ID and can refuse
/// the widget even when the app works. This lets the widget fall back to the app's latest forecast
/// instead of showing an error. The widget has its own copy of this type (it's a separate target).
struct SharedReport: Codable {
    struct Hour: Codable { let label: String; let symbol: String; let temp: Int }
    struct Day: Codable { let label: String; let symbol: String; let low: Int; let high: Int }

    var placeName: String
    var isCurrentLocation: Bool
    var temp: Int
    var condition: String
    var symbol: String
    var isDaylight: Bool
    var high: Int
    var low: Int
    var hours: [Hour]
    var days: [Day]
    var rainNote: String?
    var minuteIntensity: [Double]
    var savedAt: Date
}

extension WidgetSync {
    static let reportKey = "sharedReport"

    /// Saves this forecast for the widget if it's the place the widget shows.
    @MainActor
    static func publishReport(key: String, snapshot: WeatherSnapshot) {
        guard let shared = UserDefaults(suiteName: suiteName) else { return }

        // Which place does the widget show? "My Location" when known, otherwise the first saved city.
        let name: String
        let isCurrent: Bool
        var timeZone = TimeZone.current
        if key == WeatherPage.currentID, let home = LocationManager.lastKnown() {
            name = home.name ?? "My Location"
            isCurrent = true
        } else if LocationManager.lastKnown() == nil, let first = PlacesStore.loadSaved().first,
                  first.id.uuidString == key {
            name = first.name
            isCurrent = false
            timeZone = first.timeZone
        } else {
            return
        }

        let choice = UserDefaults.standard.string(forKey: "unitChoice") ?? "system"
        let imperial = choice == "fahrenheit" || (choice != "celsius" && Locale.current.measurementSystem == .us)
        let unit: UnitTemperature = imperial ? .fahrenheit : .celsius
        func degrees(_ m: Measurement<UnitTemperature>) -> Int { Int(m.converted(to: unit).value.rounded()) }

        let style = Date.FormatStyle(timeZone: timeZone)
        let hours = snapshot.scrubHours.prefix(6).enumerated().map { index, hour in
            SharedReport.Hour(label: index == 0 ? "Now" : hour.date.formatted(style.hour()),
                              symbol: hour.symbolName, temp: degrees(hour.temperature))
        }
        let days = snapshot.daily.prefix(5).enumerated().map { index, day in
            SharedReport.Day(label: index == 0 ? "Today" : day.date.formatted(style.weekday(.abbreviated)),
                             symbol: day.symbolName, low: degrees(day.lowTemperature), high: degrees(day.highTemperature))
        }
        let today = snapshot.daily.first
        let intensity = snapshot.minutes.map(\.intensityMMPerHour)

        let report = SharedReport(
            placeName: name, isCurrentLocation: isCurrent,
            temp: degrees(snapshot.current.temperature),
            condition: snapshot.displayConditionText,
            symbol: snapshot.displaySymbolName,
            isDaylight: snapshot.current.isDaylight,
            high: today.map { degrees($0.highTemperature) } ?? 0,
            low: today.map { degrees($0.lowTemperature) } ?? 0,
            hours: Array(hours), days: Array(days),
            rainNote: rainNote(snapshot.minutes),
            minuteIntensity: intensity, savedAt: Date())

        if let data = try? JSONEncoder().encode(report) {
            shared.set(data, forKey: reportKey)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// "Rain starting in 12 min" and friends, or nil when the next hour is dry.
    private static func rainNote(_ minutes: [MinuteWeather]) -> String? {
        let wet = minutes.indices.filter { minutes[$0].intensityMMPerHour > 0.1 }
        guard let first = wet.first, let last = wet.last else { return nil }
        let types = Set(wet.map { minutes[$0].precipitation })
        let word = types == [.snow] ? "Snow" : types == [.rain] ? "Rain" : "Precipitation"
        if first == 0 && last == minutes.count - 1 { return "\(word) for the next hour" }
        if first == 0 { return "\(word) stopping in \(last + 1) min" }
        return "\(word) starting in \(first) min"
    }
}
