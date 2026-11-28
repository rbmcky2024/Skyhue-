import SwiftUI
import WeatherKit

/// Two-column grid of condition tiles.
struct DetailsGrid: View {
    let current: CurrentWeather
    let today: DayWeather?
    let timeZone: TimeZone
    var averages: DayAverages? = nil
    var onSelect: (WeatherMetric) -> Void = { _ in }

    @Environment(AppSettings.self) private var settings

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            tappable(.feelsLike) { feelsLike }
            tappable(.uvIndex) { uvIndex }
            tappable(.humidity) { humidity }
            sunTile
            tappable(.visibility) { visibility }
            tappable(.pressure) { pressure }
            tappable(.precipitationChance) { precipitation }
            if let averages, let today {
                tappable(.temperature) { averagesTile(averages, today: today) }
            }
        }
    }

    /// How today's high compares with the long-term average high for this date.
    private func averagesTile(_ averages: DayAverages, today: DayWeather) -> some View {
        let high = settings.degrees(today.highTemperature)
        let average = settings.degrees(averages.high)
        let difference = Int((high - average).rounded())
        let sign = difference > 0 ? "+" : difference < 0 ? "−" : ""
        let relation = difference > 0 ? "above average daily high"
            : difference < 0 ? "below average daily high" : "average daily high"
        return DetailTile(title: "Averages", systemImage: "chart.line.uptrend.xyaxis",
                          value: "\(sign)\(abs(difference))°", subtitle: relation,
                          footnote: "Today's high: \(settings.temp(today.highTemperature))\nAverage high: \(settings.temp(averages.high))") {
            AverageBar(today: high, average: average)
        }
    }

    /// Makes a tile open its detail screen.
    private func tappable<Tile: View>(_ metric: WeatherMetric, @ViewBuilder _ tile: () -> Tile) -> some View {
        Button { onSelect(metric) } label: { tile() }
            .buttonStyle(.plain)
    }

    private var feelsLike: some View {
        let feels = settings.degrees(current.apparentTemperature)
        let actual = settings.degrees(current.temperature)
        let note: String = {
            if abs(feels - actual) < 2 { return "Similar to the actual temperature." }
            if feels < actual { return current.wind.speed.converted(to: .milesPerHour).value > 8
                ? "Wind is making it feel cooler." : "Feels cooler than the actual temperature." }
            return current.humidity > 0.6 ? "Humidity is making it feel warmer." : "Feels warmer than the actual temperature."
        }()
        return DetailTile(title: "Feels like", systemImage: "thermometer.medium",
                          value: settings.temp(current.apparentTemperature), footnote: note)
    }

    private var uvIndex: some View {
        let uv = current.uvIndex
        return DetailTile(title: "UV index", systemImage: "sun.max.fill",
                          value: "\(uv.value)", subtitle: uv.category.description) {
            UVBar(value: uv.value)
        }
    }

    private var humidity: some View {
        DetailTile(title: "Humidity", systemImage: "humidity",
                   value: "\(Int((current.humidity * 100).rounded()))%",
                   footnote: "The dew point is \(settings.temp(current.dewPoint)) right now.")
    }

    private var sunTile: some View {
        let style = Date.FormatStyle(timeZone: timeZone).hour().minute()
        let now = Date()
        if let sunrise = today?.sun.sunrise, let sunset = today?.sun.sunset {
            let showSunset = now > sunrise && now < sunset
            return DetailTile(
                title: showSunset ? "Sunset" : "Sunrise",
                systemImage: showSunset ? "sunset.fill" : "sunrise.fill",
                value: (showSunset ? sunset : sunrise).formatted(style),
                footnote: showSunset ? "Sunrise: \(sunrise.formatted(style))" : "Sunset: \(sunset.formatted(style))")
        }
        return DetailTile(title: "Sun", systemImage: "sun.horizon.fill", value: "—",
                          footnote: "No sunrise or sunset today.")
    }

    private var visibility: some View {
        let km = current.visibility.converted(to: .kilometers).value
        let note = km >= 16 ? "Perfectly clear view." : km >= 8 ? "Good visibility." : "Reduced visibility."
        return DetailTile(title: "Visibility", systemImage: "eye.fill",
                          value: settings.distance(current.visibility), footnote: note)
    }

    private var pressure: some View {
        let p = settings.pressure(current.pressure)
        return DetailTile(title: "Pressure", systemImage: "gauge.with.dots.needle.33percent",
                          value: p.value, unit: p.unit, footnote: current.pressureTrend.description)
    }

    private var precipitation: some View {
        let chance = today?.precipitationChance ?? 0
        return DetailTile(title: "Precipitation", systemImage: "drop.fill",
                          value: "\(Int((chance * 100).rounded()))%",
                          footnote: chance >= 0.2 ? "Chance of precipitation today." : "Not expecting much today.")
    }
}

/// A square frosted tile with a big value and a note at the bottom.
struct DetailTile<Accessory: View>: View {
    let title: String
    let systemImage: String
    let value: String
    var unit: String? = nil
    var subtitle: String? = nil
    var footnote: String? = nil
    @ViewBuilder var accessory: Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title.uppercased(), systemImage: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.6))

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.system(size: 32, weight: .regular))
                if let unit { Text(unit).font(.subheadline.weight(.semibold)) }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)

            if let subtitle {
                Text(subtitle).font(.title3.weight(.semibold))
            }

            accessory

            Spacer(minLength: 0)

            if let footnote {
                Text(footnote)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 160, alignment: .topLeading)
        .background(CardBackground())
    }
}

extension DetailTile where Accessory == EmptyView {
    init(title: String, systemImage: String, value: String, unit: String? = nil,
         subtitle: String? = nil, footnote: String? = nil) {
        self.init(title: title, systemImage: systemImage, value: value, unit: unit,
                  subtitle: subtitle, footnote: footnote, accessory: { EmptyView() })
    }
}

/// Cool-to-warm track with a tick at the average high and a dot at today's high.
struct AverageBar: View {
    let today: Double
    let average: Double

    var body: some View {
        // Pad the range so both markers sit comfortably inside the bar, however close they are.
        let low = min(today, average) - 8
        let high = max(today, average) + 8
        let span = high - low

        GeometryReader { geo in
            let width = geo.size.width
            let averageX = (average - low) / span * width
            let todayX = (today - low) / span * width
            ZStack(alignment: .leading) {
                Capsule().fill(LinearGradient(
                    colors: [Color(hex: 0x6FA8FF), Color(hex: 0xF6D84B), Color(hex: 0xFF9C3A)],
                    startPoint: .leading, endPoint: .trailing))
                Capsule()
                    .fill(.white.opacity(0.9))
                    .frame(width: 2, height: 11)
                    .offset(x: averageX - 1)
                Circle()
                    .fill(.white)
                    .overlay(Circle().stroke(.black.opacity(0.3), lineWidth: 1))
                    .frame(width: 9, height: 9)
                    .offset(x: min(max(todayX - 4.5, 0), width - 9))
            }
            .frame(height: geo.size.height)
        }
        .frame(height: 11)
        .padding(.top, 4)
        .accessibilityHidden(true)
    }
}

struct UVBar: View {
    let value: Int

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(LinearGradient(
                    colors: [.green, .yellow, .orange, .red, .purple],
                    startPoint: .leading, endPoint: .trailing))
                Circle()
                    .fill(.white)
                    .overlay(Circle().stroke(.black.opacity(0.3), lineWidth: 1))
                    .frame(width: 8, height: 8)
                    .offset(x: min(Double(value) / 11, 1) * (geo.size.width - 8))
            }
        }
        .frame(height: 5)
        .padding(.top, 4)
    }
}
