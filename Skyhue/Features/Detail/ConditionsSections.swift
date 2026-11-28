import SwiftUI
import WeatherKit

/// Heading (with an icon) plus a card: the shared look of the sections on the info screens.
struct DetailSection<Content: View>: View {
    let title: String
    var systemImage: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Group {
                if let systemImage {
                    Label(title, systemImage: systemImage)
                } else {
                    Text(title)
                }
            }
            .font(.headline)
            .foregroundStyle(.white.opacity(0.92))
            .padding(.leading, 4)
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(CardBackground())
        }
    }
}

// MARK: - Precipitation totals

/// Rain / snow totals for the last 24 hours and the next 24 hours, from hourly data.
struct PrecipitationTotalsSection: View {
    let snapshot: WeatherSnapshot

    @Environment(AppSettings.self) private var settings

    private struct Row: Identifiable {
        let title: String
        let tint: Color
        let amount: Measurement<UnitLength>
        var id: String { title }
    }

    /// Snow depth where WeatherKit provides it (iOS 18+), otherwise the liquid equivalent.
    private func snowDepth(_ hour: HourWeather) -> Measurement<UnitLength> {
        if #available(iOS 18, *) { return hour.snowfallAmount }
        return hour.precipitationAmount
    }

    private func rows(from start: Date, to end: Date) -> [Row] {
        // Sum in millimeters per type; snow uses snowfall depth rather than liquid equivalent.
        var totals: [String: Double] = [:]
        for hour in snapshot.hourlyAll where hour.date >= start && hour.date < end {
            let (title, amount): (String, Measurement<UnitLength>) = {
                switch hour.precipitation {
                case .snow: ("Snow", snowDepth(hour))
                case .sleet: ("Sleet", hour.precipitationAmount)
                case .hail: ("Hail", hour.precipitationAmount)
                case .mixed: ("Wintry Mix", hour.precipitationAmount)
                default: ("Rain", hour.precipitationAmount)
                }
            }()
            let mm = amount.converted(to: .millimeters).value
            if mm > 0 { totals[title, default: 0] += mm }
        }
        let order = ["Rain", "Snow", "Sleet", "Hail", "Wintry Mix"]
        return order.compactMap { title in
            totals[title].map { Row(title: title, tint: Color(hex: 0x5AD1E6),
                                    amount: Measurement(value: $0, unit: UnitLength.millimeters)) }
        }
    }

    var body: some View {
        let now = Date()
        DetailSection(title: "Precipitation Totals", systemImage: "drop.fill") {
            VStack(alignment: .leading, spacing: 0) {
                block("Last 24 hours", rows(from: now.addingTimeInterval(-86_400), to: now))
                Divider().overlay(.white.opacity(0.15)).padding(.horizontal, 16)
                block("Next 24 hours", rows(from: now, to: now.addingTimeInterval(86_400)))
            }
        }
    }

    private func block(_ heading: String, _ rows: [Row]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(heading.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            if rows.isEmpty {
                Text("None").font(.title3.weight(.medium)).foregroundStyle(.secondary)
            }
            ForEach(rows) { row in
                HStack {
                    Circle().fill(row.tint).frame(width: 14, height: 14)
                    Text(row.title).font(.title3.weight(.medium))
                    Spacer()
                    Text(settings.precipitation(row.amount)).font(.title3).foregroundStyle(row.tint)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Forecast summary

/// A written summary of the day, built from current conditions and the hourly/daily data.
struct ForecastSummarySection: View {
    let page: WeatherPage
    let snapshot: WeatherSnapshot

    @Environment(AppSettings.self) private var settings

    var body: some View {
        DetailSection(title: "Forecast", systemImage: "text.quote") {
            Text(summary).padding(16).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.timeZone = page.timeZone
        return calendar
    }

    private func nowPhrase(_ condition: WeatherCondition) -> String {
        switch condition {
        case .rain: "raining"
        case .heavyRain: "raining heavily"
        case .drizzle: "drizzling"
        case .snow: "snowing"
        default: condition.description.lowercased()
        }
    }

    private var summary: String {
        let current = snapshot.current
        var sentences: [String] = []

        // "64° now and raining."
        sentences.append("\(settings.temp(current.temperature)) now and \(snapshot.liveCondition?.phrase ?? nowPhrase(current.condition)).")

        // "It feels warmer, about 66°."
        let actual = settings.degrees(current.temperature)
        let feels = settings.degrees(current.apparentTemperature)
        if abs(feels - actual) >= 2 {
            sentences.append("It feels \(feels > actual ? "warmer" : "cooler"), about \(settings.temp(current.apparentTemperature)).")
        }

        // How the sky changes over the next 12 hours.
        let style = Date.FormatStyle(timeZone: page.timeZone).hour()
        let upcoming = snapshot.hourlyAll.filter { $0.date >= (calendar.dateInterval(of: .hour, for: .now)?.start ?? .now) }
            .prefix(12)
        if let first = upcoming.first {
            let label = first.condition.description
            if let change = upcoming.first(where: { $0.condition != first.condition }) {
                sentences.append("\(label) conditions until \(change.date.formatted(style)), then \(change.condition.description.lowercased()) conditions expected.")
            } else {
                sentences.append("\(label) conditions expected to continue for the next 12 hours.")
            }
        }

        // Today's range, actual and feels-like.
        if let today = snapshot.daily.first {
            let start = calendar.startOfDay(for: today.date)
            let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
            let feelsToday = snapshot.hourlyAll.filter { $0.date >= start && $0.date < end }
                .map { settings.degrees($0.apparentTemperature) }
            var range = "Today’s temperature range is from \(settings.temp(today.lowTemperature)) to \(settings.temp(today.highTemperature))"
            if let low = feelsToday.min(), let high = feelsToday.max() {
                range += " and feels like \(Int(low.rounded()))° to \(Int(high.rounded()))°"
            }
            sentences.append(range + ".")
        }
        return sentences.joined(separator: " ")
    }
}

// MARK: - Daily comparison

/// Today's low–high range against yesterday's.
struct DailyComparisonSection: View {
    let snapshot: WeatherSnapshot

    @Environment(AppSettings.self) private var settings

    var body: some View {
        if let today = snapshot.daily.first, let yesterday = snapshot.yesterday {
            let todayLow = settings.degrees(today.lowTemperature)
            let todayHigh = settings.degrees(today.highTemperature)
            let yesterdayLow = settings.degrees(yesterday.lowTemperature)
            let yesterdayHigh = settings.degrees(yesterday.highTemperature)
            let range = min(todayLow, yesterdayLow)...max(todayHigh, yesterdayHigh)

            DetailSection(title: "Daily Comparison", systemImage: "arrow.left.arrow.right") {
                VStack(alignment: .leading, spacing: 0) {
                    Text(headline(todayHigh - yesterdayHigh))
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Divider().overlay(.white.opacity(0.15))
                    VStack(spacing: 12) {
                        row("Today", today.lowTemperature, today.highTemperature, range,
                            current: settings.degrees(snapshot.current.temperature))
                        row("Yesterday", yesterday.lowTemperature, yesterday.highTemperature, range, current: nil)
                    }
                    .padding(16)
                }
            }
        }
    }

    private func headline(_ difference: Double) -> String {
        let rounded = Int(abs(difference).rounded())
        if rounded <= 2 { return "The high temperature today is similar to yesterday." }
        return "The high temperature today is \(rounded)° \(difference > 0 ? "warmer" : "cooler") than yesterday."
    }

    private func row(_ title: String, _ low: Measurement<UnitTemperature>, _ high: Measurement<UnitTemperature>,
                     _ range: ClosedRange<Double>, current: Double?) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.title3.weight(.medium)).frame(width: 96, alignment: .leading)
            Text(settings.temp(low)).font(.title3).foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
            TemperatureBar(low: settings.degrees(low), high: settings.degrees(high), range: range,
                           current: current, celsiusScale: !settings.usesImperial)
            Text(settings.temp(high)).font(.title3).frame(width: 44, alignment: .trailing)
        }
    }
}

// MARK: - Options

/// Unit pickers, in the same place Apple Weather puts them.
struct UnitOptionsSection: View {
    @Environment(AppSettings.self) private var settings

    private func temperatureLabel(_ choice: UnitChoice) -> String {
        switch choice {
        case .system: "Use system setting (\(Locale.current.measurementSystem == .us ? "°F" : "°C"))"
        case .fahrenheit: "Fahrenheit (°F)"
        case .celsius: "Celsius (°C)"
        }
    }

    var body: some View {
        @Bindable var settings = settings

        DetailSection(title: "Options", systemImage: "slider.horizontal.3") {
            VStack(spacing: 0) {
                optionRow("Temperature", value: temperatureLabel(settings.unitChoice)) {
                    Picker("Temperature", selection: $settings.unitChoice) {
                        ForEach(UnitChoice.allCases) { Text(temperatureLabel($0)).tag($0) }
                    }
                }
                Divider().overlay(.white.opacity(0.15)).padding(.leading, 16)
                optionRow("Precipitation", value: settings.precipitationUnit.label) {
                    Picker("Precipitation", selection: $settings.precipitationUnit) {
                        ForEach(PrecipitationUnit.allCases) { Text($0.label).tag($0) }
                    }
                }
            }
        }
    }

    private func optionRow<Choices: View>(_ title: String, value: String,
                                          @ViewBuilder choices: () -> Choices) -> some View {
        Menu {
            choices()
        } label: {
            HStack {
                Text(title).font(.title3.weight(.medium)).foregroundStyle(.white)
                Spacer()
                Text(value).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(16)
            .contentShape(Rectangle())
        }
    }
}
