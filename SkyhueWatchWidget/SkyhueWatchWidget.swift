//
//  SkyhueWatchWidget.swift
//  SkyhueWatchWidget
//
//  Watch face complications: current conditions and rain coming up in the next hour.
//

import WidgetKit
import SwiftUI
import WeatherKit
import CoreLocation

struct WatchWeatherEntry: TimelineEntry {
    struct Report {
        let placeName: String
        let temp: Int
        let condition: String
        let symbol: String
        let high: Int
        let low: Int
        let rainNote: String?
    }

    enum Content {
        case ready(Report)
        case noPlace
        case unavailable
    }

    let date: Date
    let content: Content

    static let sample = WatchWeatherEntry(date: .now, content: .ready(
        Report(placeName: "Cupertino", temp: 64, condition: "Rain", symbol: "cloud.rain.fill",
               high: 74, low: 60, rainNote: "Rain for the next hour")))
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> WatchWeatherEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (WatchWeatherEntry) -> Void) {
        if context.isPreview {
            completion(.sample)
        } else {
            Task { completion(await Self.load()) }
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchWeatherEntry>) -> Void) {
        Task {
            let entry = await Self.load()
            completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(30 * 60))))
        }
    }

    /// Reads the place the watch app published to the App Group, then fetches weather for it.
    nonisolated static func load() async -> WatchWeatherEntry {
        guard let shared = UserDefaults(suiteName: "group.com.rkbcreative.Skyhue"),
              let info = shared.dictionary(forKey: "place"),
              let lat = info["lat"] as? Double, let lon = info["lon"] as? Double else {
            return WatchWeatherEntry(date: .now, content: .noPlace)
        }

        let imperial: Bool = {
            switch shared.string(forKey: "unitChoice") {
            case "fahrenheit": true
            case "celsius": false
            default: Locale.current.measurementSystem == .us
            }
        }()
        let unit: UnitTemperature = imperial ? .fahrenheit : .celsius
        func degrees(_ m: Measurement<UnitTemperature>) -> Int { Int(m.converted(to: unit).value.rounded()) }
        let location = CLLocation(latitude: lat, longitude: lon)

        do {
            async let nextHour = try? WeatherService.shared.weather(for: location, including: .minute)
            let (current, daily) = try await WeatherService.shared.weather(
                for: location, including: .current, .daily)
            let today = daily.forecast.first
            let minutes = await nextHour?.forecast ?? []
            // Rain falling now that the "current conditions" label hasn't caught up with yet.
            let live = liveCondition(symbol: current.symbolName, minutes: minutes)

            return WatchWeatherEntry(date: .now, content: .ready(.init(
                placeName: info["name"] as? String ?? "My Location",
                temp: degrees(current.temperature),
                condition: live?.text ?? current.condition.description,
                symbol: live?.symbol ?? current.symbolName,
                high: today.map { degrees($0.highTemperature) } ?? 0,
                low: today.map { degrees($0.lowTemperature) } ?? 0,
                rainNote: rainNote(minutes))))
        } catch {
            // The complication's own request failed or was refused: show what the watch app last saved.
            let key = String(format: "%.3f,%.3f", lat, lon)
            if let saved = (shared.dictionary(forKey: "complicationReports")?[key]) as? [String: Any],
               let savedAt = saved["savedAt"] as? Date, Date().timeIntervalSince(savedAt) < 12 * 3_600,
               saved["imperial"] as? Bool == imperial,
               let temp = saved["temp"] as? Int, let condition = saved["condition"] as? String,
               let symbol = saved["symbol"] as? String {
                let note = saved["rainNote"] as? String
                return WatchWeatherEntry(date: .now, content: .ready(.init(
                    placeName: info["name"] as? String ?? "My Location",
                    temp: temp, condition: condition, symbol: symbol,
                    high: saved["high"] as? Int ?? 0, low: saved["low"] as? Int ?? 0,
                    rainNote: note?.isEmpty == false ? note : nil)))
            }
            return WatchWeatherEntry(date: .now, content: .unavailable)
        }
    }

    /// Rain or snow falling right now, per the minute forecast, when the current label doesn't say so.
    nonisolated private static func liveCondition(symbol: String, minutes: [MinuteWeather]) -> (symbol: String, text: String)? {
        if ["rain", "drizzle", "bolt", "snow", "sleet", "hail"].contains(where: symbol.contains) { return nil }
        func mmPerHour(_ m: MinuteWeather) -> Double {
            m.precipitationIntensity.converted(to: .metersPerSecond).value * 3_600_000
        }
        let around = minutes.filter { $0.date >= Date().addingTimeInterval(-90) }.prefix(3)
        guard let wettest = around.max(by: { mmPerHour($0) < mmPerHour($1) }), mmPerHour(wettest) > 0.1 else { return nil }
        if wettest.precipitation == .snow { return ("cloud.snow", "Snow") }
        return mmPerHour(wettest) < 0.5 ? ("cloud.drizzle", "Drizzle") : ("cloud.rain", "Rain")
    }

    nonisolated private static func rainNote(_ minutes: [MinuteWeather]) -> String? {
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

struct SkyhueWatchWidgetEntryView: View {
    let entry: WatchWeatherEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch entry.content {
        case .noPlace:
            Image(systemName: "cloud.sun.fill")
        case .unavailable:
            Image(systemName: "exclamationmark.icloud")
        case .ready(let report):
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: report.symbol).font(.system(size: 14))
                        Text("\(report.temp)°").font(.system(size: 18, weight: .semibold))
                    }
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text(report.placeName).font(.headline).lineLimit(1)
                    Text("\(report.temp)° · \(report.condition)").font(.subheadline).lineLimit(1)
                    Text(report.rainNote ?? "H:\(report.high)°  L:\(report.low)°").font(.caption).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryCorner:
                Text("\(report.temp)°")
                    .font(.system(size: 22, weight: .semibold))
                    .widgetLabel(report.rainNote ?? report.condition)
            default:
                Label("\(report.temp)° \(report.condition)", systemImage: report.symbol)
            }
        }
    }
}

struct SkyhueWatchWidget: Widget {
    let kind: String = "SkyhueWatchWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            SkyhueWatchWidgetEntryView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Weather")
        .description("Current conditions and rain coming up in the next hour.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryCorner, .accessoryInline])
    }
}

#Preview(as: .accessoryRectangular) {
    SkyhueWatchWidget()
} timeline: {
    WatchWeatherEntry.sample
}
