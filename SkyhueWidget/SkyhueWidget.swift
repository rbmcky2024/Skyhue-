//
//  SkyhueWidget.swift
//  SkyhueWidget
//

import WidgetKit
import SwiftUI
import WeatherKit
import CoreLocation

// MARK: - Model

/// Everything the widget views need, already converted to display units.
struct Report {
    struct Hour: Identifiable {
        let id = UUID()
        let label: String
        let symbol: String
        let temp: Int
    }

    struct Day: Identifiable {
        let id = UUID()
        let label: String
        let symbol: String
        let low: Int
        let high: Int
    }

    var placeName: String
    let isCurrentLocation: Bool
    let temp: Int
    var condition: String
    var symbol: String
    var isDaylight: Bool
    let high: Int
    let low: Int
    let hours: [Hour]
    let days: [Day]
    /// e.g. "Rain starting in 12 min"; nil when the next hour is dry or minute data isn't available.
    var rainNote: String?
    /// The app's color scheme (Classic, Rose, ...), applied to the sky behind the widget.
    var palette = "classic"
    /// Rain intensity for each of the next 60 minutes, in mm/h (empty where minute data isn't available).
    var minuteIntensity: [Double] = []

    static let sample = Report(
        placeName: "Cupertino", isCurrentLocation: true, temp: 64, condition: "Rain",
        symbol: "cloud.rain.fill", isDaylight: true, high: 74, low: 60,
        hours: [
            Hour(label: "Now", symbol: "cloud.rain.fill", temp: 64), Hour(label: "3PM", symbol: "cloud.fill", temp: 66),
            Hour(label: "4PM", symbol: "cloud.sun.fill", temp: 68), Hour(label: "5PM", symbol: "sun.max.fill", temp: 69),
            Hour(label: "6PM", symbol: "sun.max.fill", temp: 67), Hour(label: "7PM", symbol: "moon.stars.fill", temp: 63),
        ],
        days: [
            Day(label: "Today", symbol: "cloud.rain.fill", low: 60, high: 74), Day(label: "Sun", symbol: "cloud.fill", low: 58, high: 70),
            Day(label: "Mon", symbol: "sun.max.fill", low: 57, high: 72), Day(label: "Tue", symbol: "sun.max.fill", low: 56, high: 75),
            Day(label: "Wed", symbol: "cloud.sun.fill", low: 58, high: 73),
        ],
        rainNote: "Rain for the next hour")

    /// Sky colors that follow the conditions, like the app's backgrounds. Every stop is dark enough
    /// for white text to stand out on it: the widget's text is always white.
    var gradientStops: [UInt32] {
        if symbol.contains("bolt") { return [0x262B38, 0x40485A] }
        if symbol.contains("rain") || symbol.contains("drizzle") || symbol.contains("hail") { return [0x33424F, 0x50626F] }
        if symbol.contains("snow") || symbol.contains("sleet") { return [0x4A6684, 0x7A94AE] }
        if symbol.contains("fog") || symbol.contains("haze") || symbol.contains("smoke") || symbol == "cloud.fill" {
            return [0x4A5B6C, 0x6E7F8E]
        }
        // Partly cloudy is a softer, grayer blue than a clear sky, so it doesn't pass for one.
        if symbol.contains("cloud.sun") { return isDaylight ? [0x2468B6, 0x5896D2] : [0x0F1B38, 0x2A3B60] }
        if symbol.contains("cloud.moon") { return [0x0F1B38, 0x2A3B60] }
        return isDaylight ? [0x1D66BC, 0x4C9EE0] : [0x0B1B3A, 0x1F3A6B]
    }

    /// The sky colors with the app's color scheme (Classic, Midnight, Rose...) already applied.
    /// The scheme is worked out here, in the colors themselves, rather than with view effects such as
    /// `.saturation` or `.hueRotation`, because widgets are drawn by a restricted renderer that
    /// doesn't reliably apply those.
    var skyColors: [Color] { gradientStops.map { PaletteColor.tint($0, scheme: palette) } }
}

/// Applies a color scheme to a single color. These numbers mirror `SkyPalette` in the app (the widget
/// is a separate target and can't share that code).
enum PaletteColor {
    static func tint(_ hex: UInt32, scheme: String) -> Color {
        let (saturation, hue, brightness): (Double, Double, Double) = switch scheme {
        case "vivid": (1.4, 0, 0.03)
        case "violet": (1.05, 60, 0)
        case "forest": (1.05, -90, 0)
        case "ember": (1.15, 150, 0)
        case "rose": (1.15, 105, 0)
        case "graphite": (0, 0, 0)
        case "midnight": (0.9, 0, -0.22)
        default: (1, 0, 0)
        }

        let ui = UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                         blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getHue(&h, saturation: &s, brightness: &b, alpha: &a)

        var newHue = (h + CGFloat(hue / 360)).truncatingRemainder(dividingBy: 1)
        if newHue < 0 { newHue += 1 }
        let newSaturation = min(max(s * CGFloat(saturation), 0), 1)
        let newBrightness = min(max(b + CGFloat(brightness), 0), 1)
        return Color(UIColor(hue: newHue, saturation: newSaturation, brightness: newBrightness, alpha: 1))
    }
}

/// The forecast the app saves for the widget (a copy of `SharedReport` in the app, since the widget
/// is a separate target). The two must keep the same fields.
struct SavedReport: Codable {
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

struct WeatherEntry: TimelineEntry {
    enum Content {
        case ready(Report)
        case noPlace
        /// The weather couldn't be fetched; the text says why, so a failure isn't a mystery.
        case unavailable(String)
    }

    let date: Date
    let content: Content

    @ViewBuilder
    var background: some View {
        if case .ready(let report) = content {
            ZStack {
                // Only the sky takes the color scheme; the sun, clouds and rain keep their own colors.
                LinearGradient(colors: report.skyColors, startPoint: .top, endPoint: .bottom)
                // A still picture of the weather on the sky: rain streaks, snow, clouds, sun or stars.
                WeatherArt(symbol: report.symbol, isDaylight: report.isDaylight)
                // A little shade toward the bottom keeps the forecast rows readable on any sky.
                LinearGradient(colors: [.clear, .black.opacity(0.22)], startPoint: .top, endPoint: .bottom)
            }
        } else {
            LinearGradient(colors: [Color(hex: 0x2F7FD6), Color(hex: 0x7FC4F5)], startPoint: .top, endPoint: .bottom)
        }
    }
}

// MARK: - Provider

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> WeatherEntry {
        WeatherEntry(date: .now, content: .ready(.sample))
    }

    func getSnapshot(in context: Context, completion: @escaping (WeatherEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
        } else {
            Task { completion(await Self.load()) }
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeatherEntry>) -> Void) {
        Task {
            let entry = await Self.load()
            // WidgetKit budgets refreshes, so ask for one roughly every 30 minutes.
            completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(30 * 60))))
        }
    }

    /// Reads the place the app published through the App Group, then fetches weather for it.
    static func load() async -> WeatherEntry {
        guard let shared = UserDefaults(suiteName: "group.com.rkbcreative.Skyhue"),
              let info = shared.dictionary(forKey: "place"),
              let lat = info["lat"] as? Double, let lon = info["lon"] as? Double else {
            return WeatherEntry(date: .now, content: .noPlace)
        }

        let name = info["name"] as? String ?? "My Location"
        let timeZone = (info["tz"] as? String).flatMap(TimeZone.init(identifier:)) ?? .current
        let imperial: Bool = {
            switch shared.string(forKey: "unitChoice") {
            case "fahrenheit": true
            case "celsius": false
            default: Locale.current.measurementSystem == .us
            }
        }()
        let unit: UnitTemperature = imperial ? .fahrenheit : .celsius
        let location = CLLocation(latitude: lat, longitude: lon)

        do {
            async let nextHour = try? WeatherService.shared.weather(for: location, including: .minute)
            let (current, hourly, daily) = try await WeatherService.shared.weather(
                for: location, including: .current, .hourly, .daily)

            let style = Date.FormatStyle(timeZone: timeZone)
            let hourStart = Calendar.current.dateInterval(of: .hour, for: .now)?.start ?? .now
            let hours = hourly.forecast.filter { $0.date >= hourStart }.prefix(6).enumerated().map { index, hour in
                Report.Hour(label: index == 0 ? "Now" : hour.date.formatted(style.hour()),
                            symbol: hour.symbolName,
                            temp: Int(hour.temperature.converted(to: unit).value.rounded()))
            }
            let days = daily.forecast.prefix(5).enumerated().map { index, day in
                Report.Day(label: index == 0 ? "Today" : day.date.formatted(style.weekday(.abbreviated)),
                           symbol: day.symbolName,
                           low: Int(day.lowTemperature.converted(to: unit).value.rounded()),
                           high: Int(day.highTemperature.converted(to: unit).value.rounded()))
            }
            let today = daily.forecast.first

            let minuteForecast = await nextHour?.forecast ?? []
            var report = Report(
                placeName: name,
                isCurrentLocation: info["isCurrent"] as? Bool ?? false,
                temp: Int(current.temperature.converted(to: unit).value.rounded()),
                condition: current.condition.description,
                symbol: current.symbolName,
                isDaylight: current.isDaylight,
                high: today.map { Int($0.highTemperature.converted(to: unit).value.rounded()) } ?? 0,
                low: today.map { Int($0.lowTemperature.converted(to: unit).value.rounded()) } ?? 0,
                hours: Array(hours),
                days: Array(days),
                rainNote: rainNote(minuteForecast))
            // Blend in rain that's falling now but that the "current conditions" label hasn't caught yet.
            if let live = Self.liveCondition(symbol: current.symbolName, minutes: minuteForecast) {
                report.symbol = live.symbol
                report.condition = live.text
            }
            report.palette = shared.string(forKey: "skyPalette") ?? "classic"
            report.minuteIntensity = minuteForecast.map {
                $0.precipitationIntensity.converted(to: .metersPerSecond).value * 3_600_000
            }
            return WeatherEntry(date: .now, content: .ready(report))
        } catch {
            // The widget's own request was refused or failed. Show the forecast the app saved instead.
            if let saved = Self.savedReport(from: shared) {
                return WeatherEntry(date: .now, content: .ready(saved))
            }
            return WeatherEntry(date: .now, content: .unavailable(Self.reason(for: error)))
        }
    }

    /// Rain or snow falling right now, per the minute forecast, when the current label doesn't say so.
    /// (The app has its own copy of this in `WeatherSnapshot`; the widget is a separate target.)
    static func liveCondition(symbol: String, minutes: [MinuteWeather]) -> (symbol: String, text: String)? {
        if ["rain", "drizzle", "bolt", "snow", "sleet", "hail"].contains(where: symbol.contains) { return nil }
        let now = Date()
        let around = minutes.filter { $0.date >= now.addingTimeInterval(-90) }.prefix(3)
        func mmPerHour(_ m: MinuteWeather) -> Double {
            m.precipitationIntensity.converted(to: .metersPerSecond).value * 3_600_000
        }
        guard let wettest = around.max(by: { mmPerHour($0) < mmPerHour($1) }), mmPerHour(wettest) > 0.1 else { return nil }
        if wettest.precipitation == .snow { return ("cloud.snow", "Snow") }
        return mmPerHour(wettest) < 0.5 ? ("cloud.drizzle", "Drizzle") : ("cloud.rain", "Rain")
    }

    /// The forecast the app last saved in the shared folder, if there is one and it isn't ancient.
    static func savedReport(from shared: UserDefaults) -> Report? {
        guard let data = shared.data(forKey: "sharedReport"),
              let saved = try? JSONDecoder().decode(SavedReport.self, from: data),
              Date().timeIntervalSince(saved.savedAt) < 12 * 3_600 else { return nil }

        var report = Report(
            placeName: saved.placeName, isCurrentLocation: saved.isCurrentLocation, temp: saved.temp,
            condition: saved.condition, symbol: saved.symbol, isDaylight: saved.isDaylight,
            high: saved.high, low: saved.low,
            hours: saved.hours.map { Report.Hour(label: $0.label, symbol: $0.symbol, temp: $0.temp) },
            days: saved.days.map { Report.Day(label: $0.label, symbol: $0.symbol, low: $0.low, high: $0.high) },
            rainNote: saved.rainNote)
        report.palette = shared.string(forKey: "skyPalette") ?? "classic"
        report.minuteIntensity = saved.minuteIntensity
        return report
    }

    /// A short, plain reason for a failed fetch, for the widget to show.
    static func reason(for error: Error) -> String {
        let text = "\(error) \(error.localizedDescription)"
        if text.localizedCaseInsensitiveContains("auth") || text.contains("JWT") || text.contains("Entitlement") {
            return "WeatherKit isn’t enabled for the widget"
        }
        if (error as? URLError) != nil || text.localizedCaseInsensitiveContains("network")
            || text.localizedCaseInsensitiveContains("offline") {
            return "No connection"
        }
        return "Couldn’t load: \(error.localizedDescription)"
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

// MARK: - Views

/// The widget plus its background. Lock Screen widgets are drawn straight onto the wallpaper, so they
/// get no colored sky (a colored box there looks wrong and the text, which follows the wallpaper, vanishes).
struct SkyhueWidgetRoot: View {
    let entry: WeatherEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        SkyhueWidgetEntryView(entry: entry)
            // A soft shadow so white text holds up on any sky.
            .shadow(color: .black.opacity(family.isAccessory ? 0 : 0.28), radius: 2, y: 1)
            .containerBackground(for: .widget) {
                if family.isAccessory { Color.clear } else { entry.background }
            }
    }
}

struct SkyhueWidgetEntryView: View {
    let entry: WeatherEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch entry.content {
        case .noPlace:
            message("Open Skyhue Weather to choose a location")
        case .unavailable(let reason):
            message("Weather unavailable\n\(reason)")
        case .ready(let report):
            switch family {
            case .systemSmall: SmallView(report: report).foregroundStyle(.white)
            case .systemMedium: MediumView(report: report).foregroundStyle(.white)
            case .systemLarge: LargeView(report: report).foregroundStyle(.white)
            case .accessoryCircular: CircularView(report: report)
            case .accessoryRectangular: RectangularView(report: report)
            case .accessoryInline: Label("\(report.temp)° \(report.condition)", systemImage: report.symbol)
            default: SmallView(report: report).foregroundStyle(.white)
            }
        }
    }

    private func message(_ text: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: "cloud.sun.fill").symbolRenderingMode(.multicolor).font(.title2)
            Text(text).font(.footnote.weight(.medium)).multilineTextAlignment(.center)
        }
        .foregroundStyle(family.isAccessory ? Color.primary : Color.white)
    }
}

private extension WidgetFamily {
    var isAccessory: Bool {
        self == .accessoryCircular || self == .accessoryRectangular || self == .accessoryInline
    }
}

private struct PlaceTitle: View {
    let report: Report

    var body: some View {
        HStack(spacing: 4) {
            if report.isCurrentLocation { Image(systemName: "location.fill").font(.system(size: 9)) }
            Text(report.placeName).lineLimit(1)
        }
        .font(.footnote.weight(.semibold))
    }
}

/// "Rain starting in 12 min" if there is rain coming, otherwise today's high and low.
private struct Footnote: View {
    let report: Report

    var body: some View {
        if let note = report.rainNote {
            Label(note, systemImage: "umbrella.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color(hex: 0xBFE6FF))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        } else {
            Text("H:\(report.high)°  L:\(report.low)°").font(.caption.weight(.medium))
        }
    }
}

private struct SmallView: View {
    let report: Report

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlaceTitle(report: report)
            Text("\(report.temp)°").font(.system(size: 46, weight: .light))
            Spacer(minLength: 0)
            Image(systemName: report.symbol).symbolRenderingMode(.multicolor).font(.title3)
            Text(report.condition).font(.footnote.weight(.semibold)).lineLimit(1)
            Footnote(report: report)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct HourColumn: View {
    let hour: Report.Hour

    var body: some View {
        VStack(spacing: 6) {
            Text(hour.label).font(.caption.weight(.medium))
            Image(systemName: hour.symbol).symbolRenderingMode(.multicolor).font(.body).frame(height: 22)
            Text("\(hour.temp)°").font(.callout.weight(.medium))
        }
        .frame(maxWidth: .infinity)
    }
}

private struct MediumView: View {
    let report: Report

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                PlaceTitle(report: report)
                Text("\(report.temp)°").font(.system(size: 44, weight: .light))
                Spacer(minLength: 0)
                Text(report.condition).font(.footnote.weight(.semibold)).lineLimit(1)
                Footnote(report: report)
            }
            .frame(width: 120, alignment: .leading)

            HStack(spacing: 0) {
                ForEach(report.hours.prefix(5)) { HourColumn(hour: $0) }
            }
        }
    }
}

private struct LargeView: View {
    let report: Report

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    PlaceTitle(report: report)
                    Text("\(report.temp)°").font(.system(size: 48, weight: .light))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Image(systemName: report.symbol).symbolRenderingMode(.multicolor).font(.title)
                    Text(report.condition).font(.footnote.weight(.semibold))
                    Text("H:\(report.high)°  L:\(report.low)°").font(.caption.weight(.medium))
                }
            }

            if let note = report.rainNote {
                Label(note, systemImage: "umbrella.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(hex: 0xBFE6FF))
            }

            Divider().overlay(.white.opacity(0.3))
            HStack(spacing: 0) { ForEach(report.hours) { HourColumn(hour: $0) } }
            Divider().overlay(.white.opacity(0.3))

            VStack(spacing: 6) {
                ForEach(report.days) { day in
                    HStack {
                        Text(day.label).font(.subheadline.weight(.medium)).frame(width: 56, alignment: .leading)
                        Image(systemName: day.symbol).symbolRenderingMode(.multicolor).frame(width: 30)
                        Spacer()
                        Text("\(day.low)°").foregroundStyle(.white.opacity(0.65)).frame(width: 36, alignment: .trailing)
                        Text("\(day.high)°").frame(width: 36, alignment: .trailing)
                    }
                    .font(.subheadline)
                }
            }
        }
    }
}

private struct CircularView: View {
    let report: Report

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: report.symbol).font(.system(size: 14))
                Text("\(report.temp)°").font(.system(size: 18, weight: .semibold))
            }
        }
    }
}

private struct RectangularView: View {
    let report: Report

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(report.placeName).font(.headline).lineLimit(1)
            Text("\(report.temp)° · \(report.condition)").font(.subheadline)
            Text(report.rainNote ?? "H:\(report.high)°  L:\(report.low)°").font(.caption).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Widget

struct SkyhueWidget: Widget {
    let kind: String = "SkyhueWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            SkyhueWidgetRoot(entry: entry)
        }
        .configurationDisplayName("Weather")
        .description("Current conditions and rain coming up in the next hour.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private extension Color {
    init(hex: UInt32) {
        self = Color(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

#Preview(as: .systemSmall) {
    SkyhueWidget()
} timeline: {
    WeatherEntry(date: .now, content: .ready(.sample))
}

#Preview(as: .systemMedium) {
    SkyhueWidget()
} timeline: {
    WeatherEntry(date: .now, content: .ready(.sample))
}

#Preview(as: .systemLarge) {
    SkyhueWidget()
} timeline: {
    WeatherEntry(date: .now, content: .ready(.sample))
}

/// One entry per kind of sky, to check the white text reads on all of them (use the timeline slider).
#Preview("Skies", as: .systemMedium) {
    SkyhueWidget()
} timeline: {
    previewEntry("sun.max.fill", daylight: true, palette: "classic")
    previewEntry("sun.max.fill", daylight: true, palette: "rose")
    previewEntry("snowflake", daylight: true, palette: "classic")
    previewEntry("cloud.fog.fill", daylight: true, palette: "classic")
    previewEntry("cloud.bolt.rain.fill", daylight: false, palette: "classic")
    previewEntry("moon.stars.fill", daylight: false, palette: "classic")
}

private func previewEntry(_ symbol: String, daylight: Bool, palette: String) -> WeatherEntry {
    var report = Report.sample
    report.symbol = symbol
    report.isDaylight = daylight
    report.palette = palette
    report.rainNote = nil
    return WeatherEntry(date: .now, content: .ready(report))
}
