import SwiftUI
import Charts
import WeatherKit

/// "Next-Hour Precipitation": per-minute intensity bars, a one-line forecast, and an explainer.
struct NextHourView: View {
    let minutes: [MinuteWeather]

    @Environment(\.dismiss) private var dismiss

    private func intensity(_ minute: MinuteWeather) -> Double { minute.intensityMMPerHour }

    private static let wetThreshold = 0.05
    private static let moderate = 2.5
    private static let heavy = 7.6

    private var wetIndices: [Int] { minutes.indices.filter { intensity(minutes[$0]) > Self.wetThreshold } }

    private var word: String {
        let types = Set(wetIndices.map { minutes[$0].precipitation })
        if types == [.rain] { return "Rain" }
        if types == [.snow] { return "Snow" }
        return "Precipitation"
    }

    private var title: String {
        wetIndices.isEmpty ? "No \(word == "Rain" ? "Precipitation" : word) Expected" : "\(word) Forecasted"
    }

    private var forecastText: String {
        guard let first = wetIndices.first, let last = wetIndices.last else {
            return "No precipitation expected for the next hour."
        }
        if first == 0 && last == minutes.count - 1 { return "\(word) for the next hour." }
        if first == 0 { return "\(word) for the next \(last + 1) minutes." }
        return "\(word) starting in \(first) minutes."
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.largeTitle.weight(.semibold))
                        Text("Precipitation Intensity").font(.title3).foregroundStyle(.secondary)
                    }

                    chart

                    section("Forecast", forecastText)
                    section("About Precipitation Intensity",
                            "Intensity is calculated based on how much rain or snow falls per hour and is meant to indicate how heavy the rain or snow will feel. A downpour or heavy snowstorm can have a “heavy” intensity, while an average rainfall or lighter drizzle can have a “moderate” or “light” intensity.")
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar) // let the sky show through
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
                ToolbarItem(placement: .principal) {
                    Text("Next-Hour Precipitation").font(.headline)
                }
            }
        }
    }

    private var chart: some View {
        let start = minutes.first?.date ?? Date()
        let ticks = (0..<6).map { start.addingTimeInterval(Double($0) * 600) }

        return Chart {
            ForEach(minutes, id: \.date) { minute in
                BarMark(x: .value("Time", minute.date), y: .value("Intensity", min(intensity(minute), 10)),
                        width: 4)
                    .foregroundStyle(Color(hex: 0x5AD1E6))
            }
            RuleMark(y: .value("Moderate", Self.moderate))
                .lineStyle(StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                .foregroundStyle(.white.opacity(0.4))
                .annotation(position: .top, alignment: .leading, spacing: 2) {
                    Text("Moderate").font(.caption.weight(.bold))
                }
            RuleMark(y: .value("Heavy", Self.heavy))
                .lineStyle(StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                .foregroundStyle(.white.opacity(0.4))
                .annotation(position: .top, alignment: .leading, spacing: 2) {
                    Text("Heavy").font(.caption.weight(.bold))
                }
        }
        .chartYScale(domain: 0...10)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: ticks) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                AxisValueLabel(anchor: .topLeading) {
                    if let date = value.as(Date.self) {
                        let minute = Int(date.timeIntervalSince(start) / 60)
                        Text(minute == 0 ? "Now" : "\(minute)m").font(.callout.weight(.medium))
                    }
                }
            }
        }
        .frame(height: 280)
        .padding(14)
        .background(CardBackground())
    }

    private func section(_ heading: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(heading).font(.title3.weight(.bold))
            Text(text)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(CardBackground())
        }
    }
}
