import SwiftUI
import WeatherKit

/// The scrolling forecast: header, hourly strip, 10-day list, detail tiles, attribution.
struct WeatherContentView: View {
    let page: WeatherPage
    let snapshot: WeatherSnapshot
    /// The moment being previewed with the time scrubber; nil is now. The page owns it so the sky can follow.
    @Binding var scrubDate: Date?
    let onRefresh: () async -> Void

    @Environment(AppSettings.self) private var settings
    @Environment(\.pageInsets) private var insets
    @Environment(\.skyTheme) private var skyTheme
    @Environment(\.skyIsDaylight) private var skyIsDaylight

    private var current: CurrentWeather { snapshot.current }
    private var today: DayWeather? { snapshot.daily.first }
    /// The forecast hour being previewed, if the scrubber is held.
    private var scrubHour: HourWeather? { snapshot.scrubHour(at: scrubDate) }
    /// Very hot right now (by how it feels): the temperature glows.
    private var isHot: Bool {
        settings.weatherEffects && scrubHour == nil
            && current.apparentTemperature.converted(to: .fahrenheit).value >= 90
    }

    @State private var route: DetailRoute?

    /// The precipitation tile opens the next-hour view whenever WeatherKit has minute data for the area.
    private func open(_ metric: WeatherMetric) {
        route = metric == .precipitationChance && !snapshot.minutes.isEmpty ? .nextHour : .metric(metric)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                    .padding(.top, insets.top + 34)
                    .padding(.bottom, 26)

                if !snapshot.alerts.isEmpty {
                    AlertsCard(alerts: snapshot.alerts)
                }
                HourlyForecastCard(hours: snapshot.hourly, days: snapshot.daily, timeZone: page.timeZone)
                    .onTapGesture { open(.temperature) }
                DailyForecastCard(days: snapshot.daily, current: current, timeZone: page.timeZone)
                    .onTapGesture { open(.temperature) }
                if page.location != nil {
                    AirQualityCard(page: page)
                }
                WindCard(current: current)
                    .onTapGesture { open(.wind) }
                DetailsGrid(current: current, today: today, timeZone: page.timeZone,
                            averages: snapshot.averages, onSelect: open)
                AttributionFooter()
                    .padding(.top, 6)
                UpdatedLabel(date: snapshot.fetchedAt)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, insets.bottom + 90) // room for the floating buttons
        }
        .scrollIndicators(.hidden)
        .refreshable { await onRefresh() }
        .foregroundStyle(.white)
        .fontDesign(.rounded) // soft, rounded type throughout, to match the big numerals
        .fullScreenCover(item: $route) { route in
            Group {
                switch route {
                case .metric(let metric): MetricDetailView(metric: metric, page: page, snapshot: snapshot)
                case .nextHour: NextHourView(minutes: snapshot.minutes)
                }
            }
            // The detail screens sit on the same sky as the page behind them (and share its cards).
            .skySheet(theme: skyTheme, isDaylight: skyIsDaylight, sun: SunTimes(snapshot.daily.first))
        }
    }

    private var header: some View {
        VStack(spacing: 2) {
            HStack(spacing: 6) {
                if page.isCurrentLocation {
                    Image(systemName: "location.fill").font(.footnote)
                }
                Text(page.title)
            }
            .font(.system(size: 32, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.6)

            if page.isCurrentLocation {
                Text("My Location")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
            }

            // Big, heavy rounded numerals: Skyhue's signature, as opposed to the usual hairline-thin type.
            // While scrubbing it shows the forecast for that hour.
            Text(settings.temp(scrubHour?.temperature ?? current.temperature))
                .font(.system(size: 112, weight: .bold, design: .rounded))
                .padding(.leading, 28) // optically center (degree sign hangs right)
                .contentTransition(.numericText())
                .background {
                    // On a scorching day the number sits in a warm glow.
                    if isHot {
                        Circle()
                            .fill(RadialGradient(colors: [Color(hex: 0xFF8A3D).opacity(0.55), .clear],
                                                 center: .center, startRadius: 10, endRadius: 150))
                            .frame(width: 320, height: 320)
                            .transition(.opacity)
                    }
                }
                .animation(.easeInOut(duration: 0.4), value: isHot)

            Text(scrubHour?.condition.description ?? snapshot.displayConditionText)
                .font(.title3.weight(.medium))
                .foregroundStyle(.white.opacity(0.9))
                .contentTransition(.interpolate)

            if let today {
                Text("H:\(settings.temp(today.highTemperature))  L:\(settings.temp(today.lowTemperature))")
                    .font(.title3.weight(.medium))
            }

            // Tip for right now, hidden while looking at another hour.
            if scrubHour == nil,
               let advice = WeatherAdvice.make(snapshot: snapshot, settings: settings, timeZone: page.timeZone) {
                AdviceBanner(advice: advice).padding(.top, 12)
            }

            TimeScrubber(hours: snapshot.scrubHours, timeZone: page.timeZone, scrubDate: $scrubDate)
                .padding(.horizontal, 28)
                .padding(.top, 14)
        }
        .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
        .frame(maxWidth: .infinity)
    }
}

/// "Updated 3 min ago": how old the weather on screen is, ticking along while you look at it.
struct UpdatedLabel: View {
    let date: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { timeline in
            let minutes = max(0, Int(timeline.date.timeIntervalSince(date) / 60))
            let text = minutes < 1 ? "Updated just now"
                : minutes < 60 ? "Updated \(minutes) min ago"
                : "Updated \(minutes / 60) hr ago"
            Text(text)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
                .frame(maxWidth: .infinity)
                .accessibilityLabel(text)
        }
    }
}

// MARK: - Hourly

struct HourlyForecastCard: View {
    let hours: [HourWeather]
    let days: [DayWeather]
    let timeZone: TimeZone

    @Environment(AppSettings.self) private var settings

    private enum Item: Identifiable {
        case hour(HourWeather, isNow: Bool)
        case sun(Date, isSunrise: Bool)
        var id: Date {
            switch self {
            case .hour(let h, _): h.date
            case .sun(let d, _): d
            }
        }
        var date: Date { id }
    }

    /// Hours plus sunrise/sunset markers that fall within the window.
    private var items: [Item] {
        guard let first = hours.first, let last = hours.last else { return [] }
        var list: [Item] = hours.enumerated().map { .hour($0.element, isNow: $0.offset == 0) }
        for day in days.prefix(2) {
            if let rise = day.sun.sunrise, rise > first.date, rise < last.date {
                list.append(.sun(rise, isSunrise: true))
            }
            if let set = day.sun.sunset, set > first.date, set < last.date {
                list.append(.sun(set, isSunrise: false))
            }
        }
        return list.sorted { $0.date < $1.date }
    }

    var body: some View {
        GlassCard(title: "Hourly forecast", systemImage: "clock") {
            ScrollView(.horizontal) {
                HStack(spacing: 18) {
                    ForEach(items) { item in
                        switch item {
                        case .hour(let hour, let isNow):
                            cell(top: isNow ? "Now" : hourLabel(hour.date),
                                 symbol: hour.symbolName,
                                 chance: hour.precipitationChance,
                                 bottom: settings.temp(hour.temperature),
                                 bold: isNow)
                        case .sun(let date, let isSunrise):
                            cell(top: timeLabel(date),
                                 symbol: isSunrise ? "sunrise.fill" : "sunset.fill",
                                 chance: 0,
                                 bottom: isSunrise ? "Sunrise" : "Sunset",
                                 bold: false)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func cell(top: String, symbol: String, chance: Double, bottom: String, bold: Bool) -> some View {
        VStack(spacing: 8) {
            Text(top)
                .font(.subheadline.weight(bold ? .bold : .medium))
            VStack(spacing: 1) {
                Image(systemName: symbol)
                    .symbolRenderingMode(.multicolor)
                    .font(.title3)
                    .frame(height: 26)
                Text(chance >= 0.2 ? "\(Int((chance * 100).rounded()))%" : " ")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color(hex: 0x8FD3FF))
            }
            Text(bottom)
                .font(bottom.count > 4 ? .caption.weight(.medium) : .title3.weight(.medium))
        }
        .frame(minWidth: 44)
    }

    private func hourLabel(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(timeZone: timeZone).hour())
    }

    private func timeLabel(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(timeZone: timeZone).hour().minute())
    }
}

// MARK: - Daily

struct DailyForecastCard: View {
    let days: [DayWeather]
    let current: CurrentWeather
    let timeZone: TimeZone

    @Environment(AppSettings.self) private var settings

    var body: some View {
        let lows = days.map { settings.degrees($0.lowTemperature) }
        let highs = days.map { settings.degrees($0.highTemperature) }
        let range = (lows.min() ?? 0)...(highs.max() ?? 1)

        GlassCard(title: "\(days.count)-day forecast", systemImage: "calendar") {
            VStack(spacing: 0) {
                ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                    let isToday = index == 0
                    HStack(spacing: 12) {
                        Text(isToday ? "Today" : weekday(day.date))
                            .font(.title3.weight(.medium))
                            .frame(width: 66, alignment: .leading)

                        VStack(spacing: 0) {
                            Image(systemName: day.symbolName)
                                .symbolRenderingMode(.multicolor)
                                .font(.title3)
                            if day.precipitationChance >= 0.2 {
                                Text("\(Int((day.precipitationChance * 100).rounded()))%")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(Color(hex: 0x8FD3FF))
                            }
                        }
                        .frame(width: 34)

                        Text(settings.temp(day.lowTemperature))
                            .font(.title3.weight(.medium))
                            .foregroundStyle(.white.opacity(0.6))
                            .frame(width: 44, alignment: .trailing)

                        TemperatureBar(
                            low: settings.degrees(day.lowTemperature),
                            high: settings.degrees(day.highTemperature),
                            range: range,
                            current: isToday ? settings.degrees(current.temperature) : nil,
                            celsiusScale: !settings.usesImperial)

                        Text(settings.temp(day.highTemperature))
                            .font(.title3.weight(.medium))
                            .frame(width: 44, alignment: .trailing)
                    }
                    .padding(.vertical, 9)

                    if index < days.count - 1 {
                        Divider().overlay(.white.opacity(0.2))
                    }
                }
            }
        }
    }

    private func weekday(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(timeZone: timeZone).weekday(.abbreviated))
    }
}

/// Capsule showing a day's low→high span within the week's overall range, colored by temperature.
struct TemperatureBar: View {
    let low: Double
    let high: Double
    let range: ClosedRange<Double>
    let current: Double?
    let celsiusScale: Bool

    var body: some View {
        GeometryReader { geo in
            let span = max(range.upperBound - range.lowerBound, 1)
            let start = (low - range.lowerBound) / span * geo.size.width
            let end = (high - range.lowerBound) / span * geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(.black.opacity(0.2))
                Capsule()
                    .fill(LinearGradient(colors: [color(for: low), color(for: high)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(end - start, 6))
                    .offset(x: start)
                if let current {
                    let x = (min(max(current, range.lowerBound), range.upperBound) - range.lowerBound) / span * geo.size.width
                    Circle()
                        .fill(.white)
                        .overlay(Circle().stroke(.black.opacity(0.25), lineWidth: 1.5))
                        .frame(width: 7, height: 7)
                        .offset(x: min(max(x - 3.5, 0), geo.size.width - 7))
                }
            }
        }
        .frame(height: 5)
    }

    /// Maps a temperature to a color: icy blue → teal → green → yellow → orange → red.
    private func color(for value: Double) -> Color {
        let f = celsiusScale ? value * 9 / 5 + 32 : value
        let stops: [(Double, Color)] = [
            (10, Color(hex: 0x6FA8FF)), (35, Color(hex: 0x5AD1E6)), (55, Color(hex: 0x8EE28A)),
            (70, Color(hex: 0xF6D84B)), (85, Color(hex: 0xFF9C3A)), (100, Color(hex: 0xFF5A4A)),
        ]
        for stop in stops where f <= stop.0 { return stop.1 }
        return stops.last!.1
    }
}
