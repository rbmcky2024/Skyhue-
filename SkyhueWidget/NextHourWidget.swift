//
//  NextHourWidget.swift
//  SkyhueWidget
//
//  A widget just for the next hour of rain: place, a headline, and one bar per minute.
//

import WidgetKit
import SwiftUI

/// One bar per minute for the next 60 minutes. Dry minutes are a thin dotted tick, so a dry hour
/// still shows a clear "nothing coming" baseline instead of an empty box.
private struct MinuteBars: View {
    let intensity: [Double]
    var height: CGFloat = 34
    /// How many minutes each bar covers. The small widget is narrow, so it uses 2 (30 chunkier bars).
    var minutesPerBar = 1

    /// mm/h at which a bar is full height; heavier rain just clips.
    private let fullScale = 6.0

    /// The per-minute values, merged into bars (each bar shows the heaviest minute it covers).
    private var values: [Double] {
        // WeatherKit sends a bit more than an hour (about 85 minutes); the chart covers exactly 60.
        let minutes = intensity.isEmpty ? Array(repeating: 0.0, count: 60) : Array(intensity.prefix(60))
        guard minutesPerBar > 1 else { return minutes }
        return stride(from: 0, to: minutes.count, by: minutesPerBar).map { start in
            minutes[start..<min(start + minutesPerBar, minutes.count)].max() ?? 0
        }
    }

    var body: some View {
        let values = self.values
        HStack(alignment: .bottom, spacing: minutesPerBar > 1 ? 2 : 1.5) {
            ForEach(values.indices, id: \.self) { index in
                let value = values[index]
                Capsule()
                    .fill(value > 0.05
                          ? LinearGradient(colors: [Color(hex: 0xBFEBFF), Color(hex: 0x5AB8F0)],
                                           startPoint: .top, endPoint: .bottom)
                          : LinearGradient(colors: [.white.opacity(0.35)], startPoint: .top, endPoint: .bottom))
                    .frame(height: value > 0.05 ? max(8, height * CGFloat(min(value / fullScale, 1))) : 3)
            }
        }
        .frame(height: height, alignment: .bottom)
        .overlay(alignment: .top) {
            // Two faint guides, like the "moderate" and "heavy" lines on the in-app chart.
            VStack {
                DottedLine()
                Spacer()
                DottedLine()
            }
            .frame(height: height + 10)
            .offset(y: -5)
        }
    }
}

private struct DottedLine: View {
    var body: some View {
        Rectangle()
            .fill(.clear)
            .frame(height: 1)
            .overlay(
                GeometryReader { geo in
                    Path { path in
                        path.move(to: .zero)
                        path.addLine(to: CGPoint(x: geo.size.width, y: 0))
                    }
                    .stroke(.white.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
                }
            )
    }
}

private struct NextHourView: View {
    let report: Report
    @Environment(\.widgetFamily) private var family

    private var headline: String {
        if let note = report.rainNote { return note }
        return report.minuteIntensity.isEmpty ? "Next-hour data isn’t available here" : "No rain for the next hour"
    }

    private var isRaining: Bool { report.rainNote != nil }

    /// A shorter version for the small widget, where "Precipitation starting in 59 min" wraps to three
    /// lines and pushes everything against the edges: "Precip. in 59 min", "Rain ends in 5 min".
    private var compactHeadline: String {
        guard let note = report.rainNote else {
            return report.minuteIntensity.isEmpty ? "No next-hour data" : "No rain for the next hour"
        }
        return note
            .replacingOccurrences(of: "Precipitation", with: "Precip.")
            .replacingOccurrences(of: "starting in", with: "in")
            .replacingOccurrences(of: "stopping in", with: "ends in")
    }

    private var place: some View {
        HStack(spacing: 4) {
            Text(report.placeName).lineLimit(1)
            if report.isCurrentLocation { Image(systemName: "location.fill").font(.system(size: 10)) }
        }
        .font(.subheadline.weight(.semibold))
    }

    var body: some View {
        switch family {
        case .systemMedium: medium
        default: small
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                place
                Spacer(minLength: 4)
                Image(systemName: isRaining ? "cloud.rain.fill" : report.symbol)
                    .symbolRenderingMode(.multicolor)
                    .font(.body)
            }
            Text(compactHeadline)
                .font(.system(size: 16, weight: .semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
            MinuteBars(intensity: report.minuteIntensity, height: 24, minutesPerBar: 2)
            HStack {
                Text("Now")
                Spacer()
                Text("60m")
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white.opacity(0.7))
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.28), radius: 2, y: 1)
        .padding(.vertical, 2) // a little extra room so nothing sits on the widget's edge
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    place
                    Text("\(report.temp)°").font(.system(size: 40, weight: .light))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Image(systemName: isRaining ? "cloud.rain.fill" : report.symbol)
                        .symbolRenderingMode(.multicolor)
                        .font(.title2)
                    Text(headline).font(.subheadline.weight(.semibold)).multilineTextAlignment(.trailing)
                        .lineLimit(2).minimumScaleFactor(0.85)
                }
            }
            Spacer(minLength: 0)
            Text("Next-Hour Precipitation")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))
            MinuteBars(intensity: report.minuteIntensity, height: 26)
            HStack {
                ForEach(["Now", "10m", "20m", "30m", "40m", "50m"], id: \.self) { label in
                    Text(label)
                    if label != "50m" { Spacer() }
                }
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white.opacity(0.7))
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.28), radius: 2, y: 1)
        .padding(.vertical, 2)
    }
}

private struct NextHourEntryView: View {
    let entry: WeatherEntry

    var body: some View {
        switch entry.content {
        case .ready(let report):
            NextHourView(report: report)
        case .noPlace:
            Text("Open Skyhue Weather to choose a location").font(.footnote.weight(.medium)).multilineTextAlignment(.center)
                .foregroundStyle(.white)
        case .unavailable(let reason):
            Text("Weather unavailable\n\(reason)").font(.footnote.weight(.medium)).multilineTextAlignment(.center)
                .foregroundStyle(.white)
        }
    }
}

struct NextHourWidget: Widget {
    let kind = "SkyhueNextHourWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            NextHourEntryView(entry: entry)
                .containerBackground(for: .widget) { entry.background }
        }
        .configurationDisplayName("Next Hour")
        .description("When rain is about to start or stop, minute by minute.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private extension Color {
    init(hex: UInt32) {
        self = Color(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

#Preview(as: .systemMedium) {
    NextHourWidget()
} timeline: {
    WeatherEntry(date: .now, content: .ready({
        var report = Report.sample
        report.minuteIntensity = (0..<60).map { $0 < 8 ? 0 : 0.3 + Double($0 % 13) * 0.4 }
        return report
    }()))
}
/// The case from a real phone: a long headline on the small widget, cloudy sky, Midnight scheme.
#Preview("Small, long headline, Midnight", as: .systemSmall) {
    NextHourWidget()
} timeline: {
    WeatherEntry(date: .now, content: .ready(longHeadlineSample("midnight")))
    WeatherEntry(date: .now, content: .ready(longHeadlineSample("classic")))
}

private func longHeadlineSample(_ palette: String) -> Report {
    var report = Report.sample
    report.placeName = "Santa Ana"
    report.symbol = "cloud.sun.fill"
    report.isDaylight = true
    report.rainNote = "Precipitation starting in 59 min"
    report.palette = palette
    report.minuteIntensity = (0..<85).map { $0 > 58 ? 0.6 : 0 }
    return report
}

