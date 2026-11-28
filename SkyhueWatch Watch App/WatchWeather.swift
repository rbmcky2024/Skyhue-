//
//  WatchWeather.swift
//  SkyhueWatch Watch App
//
//  Fetches WeatherKit data for a place and boils it down to what the watch screens show.
//

import SwiftUI
import CoreLocation
import Observation
import WidgetKit
import WeatherKit

/// Everything a watch page needs, already converted to display units.
struct WatchReport {
    struct Hour: Identifiable {
        let id = UUID()
        let label: String
        let symbol: String
        let temp: Int
        let chance: Int
    }

    struct Day: Identifiable {
        let id = UUID()
        let label: String
        let symbol: String
        let low: Int
        let high: Int
    }

    let temp: Int
    let condition: String
    let symbol: String
    let isDaylight: Bool
    let high: Int
    let low: Int
    let hours: [Hour]
    let days: [Day]
    let rainNote: String?
    let imperial: Bool
    let fetchedAt: Date

    /// Sky colors that follow the conditions.
    var gradient: [Color] {
        if symbol.contains("bolt") { return [Color(hex: 0x2E3440), Color(hex: 0x4A5160)] }
        if symbol.contains("rain") || symbol.contains("drizzle") || symbol.contains("hail") {
            return [Color(hex: 0x3B4A5C), Color(hex: 0x5C6E80)]
        }
        if symbol.contains("snow") || symbol.contains("sleet") { return [Color(hex: 0x6B8BA8), Color(hex: 0xA9C0D4)] }
        if symbol.contains("fog") || symbol.contains("haze") || symbol.contains("smoke") || symbol == "cloud.fill" {
            return [Color(hex: 0x5C6F82), Color(hex: 0x8A9AAA)]
        }
        return isDaylight ? [Color(hex: 0x2F7FD6), Color(hex: 0x7FC4F5)] : [Color(hex: 0x0B1B3A), Color(hex: 0x1F3A6B)]
    }
}

@Observable
final class WatchWeatherModel {
    enum State {
        case loading
        case loaded(WatchReport)
        case failed
    }

    private(set) var states: [String: State] = [:]
    @ObservationIgnored private var inFlight: Set<String> = []

    func report(for id: String) -> WatchReport? {
        if case .loaded(let report) = states[id] { return report }
        return nil
    }

    func load(_ place: WatchPlace, imperial: Bool, force: Bool = false) async {
        if !force, let report = report(for: place.id), report.imperial == imperial,
           Date().timeIntervalSince(report.fetchedAt) < 10 * 60 { return }
        guard !inFlight.contains(place.id) else { return }
        inFlight.insert(place.id)
        defer { inFlight.remove(place.id) }

        if states[place.id] == nil { states[place.id] = .loading }
        do {
            let report = try await Self.fetch(place, imperial: imperial)
            states[place.id] = .loaded(report)
            Self.saveForComplication(report, place: place)
        } catch {
            if report(for: place.id) == nil { states[place.id] = .failed }
        }
    }

    /// Leaves this forecast in the shared folder so the watch-face complication can fall back on it if its own
    /// request fails (and so it shows exactly what the app does).
    private static func saveForComplication(_ report: WatchReport, place: WatchPlace) {
        guard let shared = UserDefaults(suiteName: WatchStore.suiteName) else { return }
        let cutoff = Date().addingTimeInterval(-12 * 3_600)
        var all = (shared.dictionary(forKey: "complicationReports") ?? [:]).filter {
            (($0.value as? [String: Any])?["savedAt"] as? Date ?? .distantPast) > cutoff
        }
        all[String(format: "%.3f,%.3f", place.latitude, place.longitude)] = [
            "temp": report.temp, "condition": report.condition, "symbol": report.symbol,
            "high": report.high, "low": report.low, "rainNote": report.rainNote ?? "",
            "imperial": report.imperial, "savedAt": Date(),
        ] as [String: Any]
        shared.set(all, forKey: "complicationReports")
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func fetch(_ place: WatchPlace, imperial: Bool) async throws -> WatchReport {
        let unit: UnitTemperature = imperial ? .fahrenheit : .celsius
        func degrees(_ m: Measurement<UnitTemperature>) -> Int { Int(m.converted(to: unit).value.rounded()) }

        async let nextHour = try? WeatherService.shared.weather(for: place.location, including: .minute)
        let (current, hourly, daily) = try await WeatherService.shared.weather(
            for: place.location, including: .current, .hourly, .daily)

        let style = Date.FormatStyle(timeZone: place.timeZone)
        let hourStart = Calendar.current.dateInterval(of: .hour, for: .now)?.start ?? .now
        let hours = hourly.forecast.filter { $0.date >= hourStart }.prefix(12).enumerated().map { index, hour in
            WatchReport.Hour(label: index == 0 ? "Now" : hour.date.formatted(style.hour()),
                             symbol: hour.symbolName, temp: degrees(hour.temperature),
                             chance: Int((hour.precipitationChance * 100).rounded()))
        }
        let days = daily.forecast.prefix(7).enumerated().map { index, day in
            WatchReport.Day(label: index == 0 ? "Today" : day.date.formatted(style.weekday(.abbreviated)),
                            symbol: day.symbolName, low: degrees(day.lowTemperature), high: degrees(day.highTemperature))
        }
        let today = daily.forecast.first

        // Rain falling now that the "current conditions" label hasn't caught up with yet.
        let minuteForecast = await nextHour?.forecast ?? []
        let live = liveCondition(symbol: current.symbolName, minutes: minuteForecast)

        return WatchReport(
            temp: degrees(current.temperature),
            condition: live?.text ?? current.condition.description,
            symbol: live?.symbol ?? current.symbolName,
            isDaylight: current.isDaylight,
            high: today.map { degrees($0.highTemperature) } ?? 0,
            low: today.map { degrees($0.lowTemperature) } ?? 0,
            hours: Array(hours),
            days: Array(days),
            rainNote: rainNote(minuteForecast),
            imperial: imperial,
            fetchedAt: Date())
    }

    /// Rain or snow falling right now, per the minute forecast, when the current label doesn't say so.
    private static func liveCondition(symbol: String, minutes: [MinuteWeather]) -> (symbol: String, text: String)? {
        if ["rain", "drizzle", "bolt", "snow", "sleet", "hail"].contains(where: symbol.contains) { return nil }
        func mmPerHour(_ m: MinuteWeather) -> Double {
            m.precipitationIntensity.converted(to: .metersPerSecond).value * 3_600_000
        }
        let around = minutes.filter { $0.date >= Date().addingTimeInterval(-90) }.prefix(3)
        guard let wettest = around.max(by: { mmPerHour($0) < mmPerHour($1) }), mmPerHour(wettest) > 0.1 else { return nil }
        if wettest.precipitation == .snow { return ("cloud.snow", "Snow") }
        return mmPerHour(wettest) < 0.5 ? ("cloud.drizzle", "Drizzle") : ("cloud.rain", "Rain")
    }

    private static func rainNote(_ minutes: [MinuteWeather]) -> String? {
        func mmPerHour(_ m: MinuteWeather) -> Double {
            m.precipitationIntensity.converted(to: .metersPerSecond).value * 3_600_000
        }
        let wet = minutes.indices.filter { mmPerHour(minutes[$0]) > 0.1 }
        guard let first = wet.first, let last = wet.last else { return nil }

        let types = Set(wet.map { minutes[$0].precipitation })
        let word = types == [.snow] ? "Snow" : types == [.rain] ? "Rain" : "Precipitation"
        if first == 0 && last == minutes.count - 1 { return "\(word) for the next hour" }
        if first == 0 { return "\(word) stopping in \(last + 1) min" }
        return "\(word) starting in \(first) min"
    }
}

extension View {
    /// Re-tints a gradient with the color scheme chosen in the iPhone app. These numbers mirror
    /// `SkyPalette` in the app (the watch app is a separate target and can't share that code).
    func paletteTint(_ name: String) -> some View {
        let (saturation, hue, brightness): (Double, Double, Double) = switch name {
        case "vivid": (1.4, 0, 0.03)
        case "violet": (1.05, 60, 0)
        case "forest": (1.05, -90, 0)
        case "ember": (1.15, 150, 0)
        case "rose": (1.15, 105, 0)
        case "graphite": (0, 0, 0)
        case "midnight": (0.9, 0, -0.22)
        default: (1, 0, 0)
        }
        return self.saturation(saturation).hueRotation(.degrees(hue)).brightness(brightness)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
