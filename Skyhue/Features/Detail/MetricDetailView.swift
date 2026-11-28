import SwiftUI
import Charts
import WeatherKit

/// A measurement that has its own detail screen.
enum WeatherMetric: String, Identifiable {
    case temperature, feelsLike, uvIndex, humidity, wind, visibility, pressure, precipitationChance
    var id: String { rawValue }

    var title: String {
        switch self {
        case .temperature: "Conditions"
        case .feelsLike: "Feels Like"
        case .uvIndex: "UV Index"
        case .humidity: "Humidity"
        case .wind: "Wind"
        case .visibility: "Visibility"
        case .pressure: "Pressure"
        case .precipitationChance: "Chance of Precipitation"
        }
    }

    var systemImage: String {
        switch self {
        case .temperature: "cloud.sun.fill"
        case .feelsLike: "thermometer.medium"
        case .uvIndex: "sun.max.fill"
        case .humidity: "humidity"
        case .wind: "wind"
        case .visibility: "eye.fill"
        case .pressure: "gauge.with.dots.needle.33percent"
        case .precipitationChance: "drop.fill"
        }
    }

    var tint: Color {
        switch self {
        case .temperature, .feelsLike: Color(hex: 0xF6D84B)
        case .uvIndex: Color(hex: 0xFF9C3A)
        default: Color(hex: 0x5AD1E6)
        }
    }

    var about: String {
        switch self {
        case .temperature, .feelsLike:
            "Feels Like conveys how warm or cold it feels and can be different from the actual temperature. The Feels Like temperature is affected by humidity, sunlight, and wind."
        case .uvIndex:
            "The UV index measures the strength of the sun's ultraviolet radiation. The higher the number, the sooner skin can burn. 0–2 is low, 3–5 moderate, 6–7 high, 8–10 very high and 11+ extreme."
        case .humidity:
            "Relative humidity is the amount of water vapor in the air compared with the most it can hold at that temperature. High humidity makes warm weather feel hotter."
        case .wind:
            "Wind speed is the sustained speed of the wind. Gusts are brief increases above that. Direction is the compass bearing the wind is blowing from."
        case .visibility:
            "Visibility is the distance at which objects can be clearly seen. Fog, haze, rain and snow all reduce it."
        case .pressure:
            "Barometric pressure is the weight of the atmosphere. Falling pressure often signals approaching storms; rising pressure usually means settled weather."
        case .precipitationChance:
            "The chance of precipitation is the likelihood that measurable rain or snow falls at your location during the hour."
        }
    }
}

/// Which detail screen a tap should open.
enum DetailRoute: Identifiable {
    case metric(WeatherMetric)
    case nextHour

    var id: String {
        switch self {
        case .metric(let metric): metric.rawValue
        case .nextHour: "nextHour"
        }
    }
}

/// Detail screen for one measurement: a hero summary, a day picker, an interactive hourly chart with
/// the day's high / low / average, and the explanations behind it. It sits on the same sky as the
/// forecast and uses the same cards.
struct MetricDetailView: View {
    let metric: WeatherMetric
    let page: WeatherPage
    let snapshot: WeatherSnapshot

    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var dayIndex = 0
    @State private var showFeelsLike: Bool
    /// Where a finger is on each chart, so touching a chart reads out that hour.
    @State private var mainSelection: Date?
    @State private var chanceSelection: Date?

    init(metric: WeatherMetric, page: WeatherPage, snapshot: WeatherSnapshot) {
        self.metric = metric
        self.page = page
        self.snapshot = snapshot
        _showFeelsLike = State(initialValue: metric == .feelsLike)
    }

    private var isTemperature: Bool { metric == .temperature || metric == .feelsLike }
    private var chartMetric: WeatherMetric { isTemperature ? (showFeelsLike ? .feelsLike : .temperature) : metric }

    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.timeZone = page.timeZone
        return calendar
    }

    private var days: [DayWeather] { Array(snapshot.daily.prefix(8)) }
    private var selectedDay: DayWeather? { days.indices.contains(dayIndex) ? days[dayIndex] : nil }

    private var dayStart: Date {
        calendar.startOfDay(for: selectedDay?.date ?? Date())
    }

    private var dayEnd: Date { calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart.addingTimeInterval(86_400) }

    private var hours: [HourWeather] {
        snapshot.hourlyAll.filter { $0.date >= dayStart && $0.date < dayEnd }
    }

    private func formatter() -> Date.FormatStyle { Date.FormatStyle(timeZone: page.timeZone) }

    @Environment(\.skyTheme) private var pageTheme
    @Environment(\.skyIsDaylight) private var pageIsDaylight
    @Environment(\.skySun) private var pageSun

    /// The sky for the selected day: today keeps the page's live sky; other days follow that day's
    /// own forecast, in daylight.
    private var daySky: (theme: SkyTheme, isDaylight: Bool) {
        guard dayIndex > 0, let day = selectedDay else { return (pageTheme, pageIsDaylight) }
        return (SkyTheme(symbolName: day.symbolName), true)
    }

    var body: some View {
        let sky = daySky
        ZStack {
            SkyBackground(theme: sky.theme, isDaylight: sky.isDaylight, sun: dayIndex == 0 ? pageSun : nil)
            content
        }
        // Cards and rows inside pick up the selected day's weather too.
        .environment(\.skyTheme, sky.theme)
        .environment(\.skyIsDaylight, sky.isDaylight)
        .animation(.easeInOut(duration: 0.5), value: dayIndex)
    }

    private var content: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    hero
                    dayStrip
                    mainChartCard

                    if isTemperature {
                        DetailSection(title: "Chance of Precipitation", systemImage: "drop.fill") {
                            VStack(alignment: .leading, spacing: 10) {
                                if let day = selectedDay {
                                    Text("\(dayIndex == 0 ? "Today’s" : "The day’s") chance: \(Int((day.precipitationChance * 100).rounded()))%")
                                        .font(.subheadline)
                                        .foregroundStyle(.white.opacity(0.75))
                                }
                                chart(for: .precipitationChance, selection: $chanceSelection)
                            }
                            .padding(16)
                        }

                        // These describe "now", so they only make sense on today's tab.
                        if dayIndex == 0 {
                            PrecipitationTotalsSection(snapshot: snapshot)
                            ForecastSummarySection(page: page, snapshot: snapshot)
                            DailyComparisonSection(snapshot: snapshot)
                        }
                    }

                    DetailSection(title: "About \(isTemperature ? "Feels Like Temperature" : metric.title)",
                                  systemImage: "info.circle") {
                        Text(metric.about)
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if isTemperature { UnitOptionsSection() }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .fontDesign(.rounded)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar) // let the sky show through
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
                ToolbarItem(placement: .principal) {
                    // An HStack, not a Label: toolbar Labels show only their icon.
                    HStack(spacing: 6) {
                        Image(systemName: metric.systemImage)
                        Text(metric.title)
                    }
                    .font(.headline)
                }
            }
        }
    }

    // MARK: Hero

    /// What the big number at the top says, for the selected day.
    private var heroInfo: (value: String, subtitle: String?, symbol: String) {
        let current = snapshot.current
        let day = selectedDay
        let today = dayIndex == 0
        let weatherSymbol = today ? snapshot.displaySymbolName : (day?.symbolName ?? current.symbolName)
        let condition = today ? snapshot.displayConditionText : (day?.condition.description ?? "")
        let high = day.map { settings.temp($0.highTemperature) } ?? "–"
        let low = day.map { settings.temp($0.lowTemperature) } ?? "–"

        switch metric {
        case .temperature:
            return today ? (settings.temp(current.temperature), "\(condition)  ·  H:\(high)  L:\(low)", weatherSymbol)
                         : (high, "\(condition)  ·  Low \(low)", weatherSymbol)
        case .feelsLike:
            return today ? (settings.temp(current.apparentTemperature),
                            "Actual \(settings.temp(current.temperature))  ·  \(condition)", weatherSymbol)
                         : (high, "\(condition)  ·  Low \(low)", weatherSymbol)
        case .precipitationChance:
            return ("\(Int(((day?.precipitationChance ?? 0) * 100).rounded()))%", condition, weatherSymbol)
        case .uvIndex:
            return today ? ("\(current.uvIndex.value)", current.uvIndex.category.description, metric.systemImage)
                         : (peakText(.uvIndex), "Peak of the day", metric.systemImage)
        case .humidity:
            return today ? ("\(Int((current.humidity * 100).rounded()))%",
                            "Dew point \(settings.temp(current.dewPoint))", metric.systemImage)
                         : (averageText(.humidity), "Daily average", metric.systemImage)
        case .wind:
            let speed = settings.speed(current.wind.speed)
            return today ? ("\(speed.value) \(speed.unit)", "From the \(current.wind.compassDirection.description)", metric.systemImage)
                         : (averageText(.wind), "Daily average", metric.systemImage)
        case .visibility:
            return today ? (settings.distance(current.visibility), "Right now", metric.systemImage)
                         : (averageText(.visibility), "Daily average", metric.systemImage)
        case .pressure:
            let pressure = settings.pressure(current.pressure)
            return today ? ("\(pressure.value) \(pressure.unit)", current.pressureTrend.description, metric.systemImage)
                         : (averageText(.pressure), "Daily average", metric.systemImage)
        }
    }

    private var hero: some View {
        let info = heroInfo
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(dayStart.formatted(formatter().weekday(.wide).month(.abbreviated).day()).uppercased())
                    .font(.caption.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(.white.opacity(0.7))
                // The number is big; its unit ("mph", "inHg") is a smaller companion, not the same size.
                let parts = info.value.split(separator: " ", maxSplits: 1).map(String.init)
                let hasUnit = parts.count == 2 && (parts[0].first?.isNumber ?? false)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(hasUnit ? parts[0] : info.value)
                        .font(.system(size: 52, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                    if hasUnit {
                        Text(parts[1])
                            .font(.system(size: 22, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                if let subtitle = info.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: info.symbol)
                .symbolRenderingMode(.multicolor)
                .font(.system(size: 54))
                .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardBackground())
        .animation(.easeInOut(duration: 0.25), value: dayIndex)
    }

    // MARK: Day strip

    /// A chip per day: weekday, date, and that day's weather. The chosen one is filled in.
    private var dayStrip: some View {
        HStack(spacing: 6) {
            ForEach(days.indices, id: \.self) { index in
                let selected = index == dayIndex
                Button {
                    withAnimation(.snappy(duration: 0.25)) { dayIndex = index }
                    mainSelection = nil
                    chanceSelection = nil
                } label: {
                    VStack(spacing: 6) {
                        Text(days[index].date.formatted(formatter().weekday(.narrow)))
                            .font(.caption.weight(.semibold))
                            .opacity(selected ? 0.8 : 0.65)
                        Text(days[index].date.formatted(formatter().day()))
                            .font(.title3.weight(.bold))
                        Image(systemName: days[index].symbolName)
                            .symbolRenderingMode(.multicolor)
                            .font(.system(size: 14))
                            .frame(height: 16)
                    }
                    .foregroundStyle(selected ? Color.black : Color.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background {
                        if selected {
                            Capsule().fill(.white).shadow(color: .black.opacity(0.2), radius: 5, y: 2)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(days[index].date.formatted(formatter().weekday(.wide).month().day()))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(6)
        .background(.black.opacity(0.18), in: Capsule())
        .sensoryFeedback(.selection, trigger: dayIndex)
    }

    // MARK: Main chart

    private var mainChartCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if isTemperature {
                Picker("Temperature", selection: $showFeelsLike) {
                    Text("Actual").tag(false)
                    Text("Feels Like").tag(true)
                }
                .pickerStyle(.segmented)
            } else {
                Label(metric.title, systemImage: metric.systemImage)
                    .font(.headline)
            }

            chart(for: chartMetric, selection: $mainSelection)
            statsRow(for: chartMetric)

            if isTemperature {
                Text(showFeelsLike ? "How the temperature feels, including wind and humidity."
                                   : "The actual air temperature.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(16)
        .background(CardBackground())
    }

    /// Highest, lowest and average for the day, with when the extremes happen.
    @ViewBuilder
    private func statsRow(for metric: WeatherMetric) -> some View {
        let pairs = hours.map { ($0, value(metric, $0)) }
        if let high = pairs.max(by: { $0.1 < $1.1 }), let low = pairs.min(by: { $0.1 < $1.1 }) {
            let average = pairs.map(\.1).reduce(0, +) / Double(pairs.count)
            HStack(spacing: 10) {
                stat("Highest", valueText(metric, high.1), high.0.date.formatted(formatter().hour()))
                stat("Lowest", valueText(metric, low.1), low.0.date.formatted(formatter().hour()))
                stat("Average", valueText(metric, average), nil)
            }
        }
    }

    private func stat(_ title: String, _ value: String, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.65))
            Text(value).font(.title3.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
            Text(detail ?? " ").font(.caption2).foregroundStyle(.white.opacity(0.6))
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Chart

    /// A smooth hourly chart for the day. Touch it and drag to read any hour; the high and low are
    /// marked, and today's chart shows where "now" is.
    private func chart(for metric: WeatherMetric, selection: Binding<Date?>) -> some View {
        let points = hours
        let values = points.map { value(metric, $0) }
        let domain = yDomain(for: metric, values: values)
        let ticks = (0..<4).compactMap { calendar.date(byAdding: .hour, value: $0 * 6, to: dayStart) }
        let isBars = metric == .precipitationChance
        let peak = zip(points, values).max { $0.1 < $1.1 }
        let trough = zip(points, values).min { $0.1 < $1.1 }
        let picked = selection.wrappedValue.flatMap { date in
            points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
        }
        let now = Date()
        let showsNow = dayIndex == 0 && now >= dayStart && now < dayEnd

        return Group {
            if points.isEmpty {
                Text("No hourly data for this day.")
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                Chart {
                    ForEach(points, id: \.date) { hour in
                        if isBars {
                            BarMark(x: .value("Time", hour.date, unit: .hour),
                                    y: .value("Value", value(metric, hour)), width: .fixed(7))
                                .foregroundStyle(LinearGradient(colors: [metric.tint, metric.tint.opacity(0.3)],
                                                                startPoint: .top, endPoint: .bottom))
                                .cornerRadius(3)
                        } else {
                            // Fill only down to the bottom of the visible range, not down to zero,
                            // otherwise the fill spills out of the chart and over the content below.
                            AreaMark(x: .value("Time", hour.date),
                                     yStart: .value("Base", domain.lowerBound),
                                     yEnd: .value("Value", value(metric, hour)))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(LinearGradient(colors: [metric.tint.opacity(0.5), metric.tint.opacity(0.02)],
                                                                startPoint: .top, endPoint: .bottom))
                            LineMark(x: .value("Time", hour.date), y: .value("Value", value(metric, hour)))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(metric.tint)
                                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                        }
                    }

                    if showsNow {
                        RuleMark(x: .value("Now", now))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            .foregroundStyle(.white.opacity(0.45))
                            .annotation(position: .top, spacing: 2) {
                                Text("Now").font(.caption2.weight(.bold)).foregroundStyle(.white.opacity(0.8))
                            }
                    }

                    // Mark the day's high and low on the line.
                    if !isBars, let peak, let trough, picked == nil {
                        PointMark(x: .value("Time", peak.0.date), y: .value("Value", peak.1))
                            .symbolSize(60).foregroundStyle(.white)
                            // overflowResolution keeps the label inside the chart instead of cut off at an edge.
                            .annotation(position: .top, spacing: 4,
                                        overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                                Text(valueText(metric, peak.1)).font(.caption.weight(.bold))
                            }
                        if trough.0.date != peak.0.date {
                            PointMark(x: .value("Time", trough.0.date), y: .value("Value", trough.1))
                                .symbolSize(60).foregroundStyle(.white)
                                .annotation(position: .bottom, spacing: 4,
                                            overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                                    Text(valueText(metric, trough.1)).font(.caption.weight(.bold))
                                }
                        }
                    }

                    // The hour under your finger.
                    if let picked {
                        RuleMark(x: .value("Selected", picked.date))
                            .foregroundStyle(.white.opacity(0.55))
                            .annotation(position: .top, spacing: 4,
                                        overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                                VStack(spacing: 1) {
                                    Text(picked.date.formatted(formatter().hour()))
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.white.opacity(0.75))
                                    Text(valueText(metric, value(metric, picked)))
                                        .font(.callout.weight(.bold))
                                }
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                        PointMark(x: .value("Time", picked.date), y: .value("Value", value(metric, picked)))
                            .symbolSize(110).foregroundStyle(.white)
                    }
                }
                .chartXSelection(value: selection)
                .chartXScale(domain: dayStart...dayEnd)
                .chartYScale(domain: domain)
                .chartXAxis {
                    AxisMarks(values: ticks) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                            .foregroundStyle(.white.opacity(0.25))
                        AxisValueLabel(anchor: .topLeading) {
                            if let date = value.as(Date.self) {
                                Text(date.formatted(formatter().hour())).font(.caption.weight(.medium))
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .trailing) { value in
                        AxisGridLine().foregroundStyle(.white.opacity(0.18))
                        AxisValueLabel {
                            if let number = value.as(Double.self) {
                                // Units are on the headline and stat tiles; the axis just needs numbers.
                                Text("\(axisText(number, metric: metric))\(axisSuffix(metric))")
                            }
                        }
                    }
                }
                .frame(height: 230)
                .padding(.top, 14) // room for the "Now" label above the plot
                .sensoryFeedback(.selection, trigger: picked?.date)
            }
        }
    }

    private func yDomain(for metric: WeatherMetric, values: [Double]) -> ClosedRange<Double> {
        switch metric {
        case .humidity, .precipitationChance: return 0...100
        case .uvIndex: return 0...max(11, (values.max() ?? 0).rounded(.up))
        default:
            let low = values.min() ?? 0
            let high = values.max() ?? 1
            // Pad by a fifth of the range, but at least a sensible amount for the unit: a flat
            // reading like pressure shouldn't be drawn over a huge empty scale.
            let minimumPad: Double
            switch metric {
            case .pressure: minimumPad = settings.usesImperial ? 0.05 : 1.5
            case .visibility: minimumPad = 1
            default: minimumPad = 2
            }
            let pad = max((high - low) * 0.25, minimumPad)
            return max(metric == .wind || metric == .visibility ? 0 : -.infinity, low - pad)...(high + pad)
        }
    }

    // MARK: Values

    private func value(_ metric: WeatherMetric, _ hour: HourWeather) -> Double {
        let imperial = settings.usesImperial
        switch metric {
        case .temperature: return settings.degrees(hour.temperature)
        case .feelsLike: return settings.degrees(hour.apparentTemperature)
        case .uvIndex: return Double(hour.uvIndex.value)
        case .humidity: return hour.humidity * 100
        case .wind: return hour.wind.speed.converted(to: imperial ? .milesPerHour : .kilometersPerHour).value
        case .visibility: return hour.visibility.converted(to: imperial ? .miles : .kilometers).value
        case .pressure: return hour.pressure.converted(to: imperial ? .inchesOfMercury : .hectopascals).value
        case .precipitationChance: return hour.precipitationChance * 100
        }
    }

    private func suffix(_ metric: WeatherMetric) -> String {
        let imperial = settings.usesImperial
        switch metric {
        case .temperature, .feelsLike: return "°"
        case .humidity, .precipitationChance: return "%"
        case .uvIndex: return ""
        case .wind: return imperial ? " mph" : " km/h"
        case .visibility: return imperial ? " mi" : " km"
        case .pressure: return imperial ? " inHg" : " hPa"
        }
    }

    /// Axis labels keep short symbols (°, %) but drop long units (mph, inHg).
    private func axisSuffix(_ metric: WeatherMetric) -> String {
        switch metric {
        case .temperature, .feelsLike: "°"
        case .humidity, .precipitationChance: "%"
        default: ""
        }
    }

    private func axisText(_ number: Double, metric: WeatherMetric) -> String {
        // Pressure in inHg moves in hundredths, so the axis needs two decimals to tell its ticks apart.
        let digits = metric == .pressure && settings.usesImperial ? 2 : 0
        return number.formatted(.number.precision(.fractionLength(digits)))
    }

    /// A reading with its unit, e.g. "74°", "12 mph", "29.85 inHg".
    private func valueText(_ metric: WeatherMetric, _ number: Double) -> String {
        let digits: Int
        switch metric {
        case .pressure: digits = settings.usesImperial ? 2 : 0
        case .visibility: digits = 1
        default: digits = 0
        }
        return number.formatted(.number.precision(.fractionLength(digits))) + suffix(metric)
    }

    private func averageText(_ metric: WeatherMetric) -> String {
        let all = hours.map { value(metric, $0) }
        guard !all.isEmpty else { return "–" }
        return valueText(metric, all.reduce(0, +) / Double(all.count))
    }

    private func peakText(_ metric: WeatherMetric) -> String {
        guard let peak = hours.map({ value(metric, $0) }).max() else { return "–" }
        return valueText(metric, peak)
    }
}
