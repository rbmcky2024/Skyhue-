import SwiftUI
import WeatherKit

extension WeatherSnapshot {
    /// The next 24 hours, starting with the current one: the stretch the time scrubber covers.
    var scrubHours: [HourWeather] {
        let start = Calendar.current.dateInterval(of: .hour, for: .now)?.start ?? .now
        let source = hourlyAll.isEmpty ? hourly : hourlyAll
        return Array(source.filter { $0.date >= start }.prefix(25))
    }

    /// The forecast hour closest to `date`, or nil when not scrubbing.
    func scrubHour(at date: Date?) -> HourWeather? {
        guard let date else { return nil }
        return scrubHours.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }
}

/// A rail you drag along to see how the day unfolds. While your finger is down the whole screen
/// travels to that hour (temperature, conditions, the colour of the sky, the sun's position), and it
/// springs back to now when you let go.
struct TimeScrubber: View {
    let hours: [HourWeather]
    let timeZone: TimeZone
    @Binding var scrubDate: Date?

    @Environment(AppSettings.self) private var settings
    @State private var lastIndex = -1

    private let thumbSize: CGFloat = 30

    private var start: Date { hours.first?.date ?? .now }
    private var end: Date { hours.last?.date ?? .now }
    private var span: TimeInterval { max(end.timeIntervalSince(start), 1) }

    /// 0...1 along the rail.
    private var fraction: CGFloat {
        guard let scrubDate else { return 0 }
        return CGFloat(min(max(scrubDate.timeIntervalSince(start) / span, 0), 1))
    }

    private var scrubbedHour: HourWeather? {
        guard let scrubDate else { return nil }
        return hours.min { abs($0.date.timeIntervalSince(scrubDate)) < abs($1.date.timeIntervalSince(scrubDate)) }
    }

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geo in
                let travel = max(geo.size.width - thumbSize, 1)
                ZStack(alignment: .leading) {
                    // Rail with a tick for every three hours.
                    Capsule().fill(.white.opacity(0.18)).frame(height: 6)
                        .padding(.horizontal, thumbSize / 2)
                    ForEach(Array(stride(from: 0, to: hours.count, by: 3)), id: \.self) { index in
                        Circle().fill(.white.opacity(0.4)).frame(width: 4, height: 4)
                            .offset(x: thumbSize / 2 - 2 + travel * CGFloat(index) / CGFloat(max(hours.count - 1, 1)))
                    }
                    // How far along we are.
                    Capsule().fill(.white.opacity(0.5))
                        .frame(width: thumbSize / 2 + travel * fraction, height: 6)

                    // The thumb carries the weather icon of the hour it's on.
                    Circle()
                        .fill(.white)
                        .frame(width: thumbSize, height: thumbSize)
                        .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                        .overlay {
                            Image(systemName: (scrubbedHour ?? hours.first)?.symbolName ?? "clock")
                                .symbolRenderingMode(.multicolor)
                                .font(.system(size: 15))
                        }
                        .scaleEffect(scrubDate == nil ? 1 : 1.18)
                        .offset(x: travel * fraction)
                        .animation(.spring(duration: 0.25), value: scrubDate == nil)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let f = min(max((value.location.x - thumbSize / 2) / travel, 0), 1)
                            scrubDate = start.addingTimeInterval(span * f)
                            let index = Int((f * CGFloat(max(hours.count - 1, 1))).rounded())
                            if index != lastIndex {
                                if lastIndex != -1 { UISelectionFeedbackGenerator().selectionChanged() }
                                lastIndex = index
                            }
                        }
                        .onEnded { _ in
                            lastIndex = -1
                            withAnimation(.spring(duration: 0.55, bounce: 0.2)) { scrubDate = nil }
                        }
                )
            }
            .frame(height: thumbSize + 4)
            .accessibilityElement()
            .accessibilityLabel("Time scrubber")
            .accessibilityValue(scrubbedHour.map { label(for: $0) } ?? "Now")
            .accessibilityAdjustableAction { direction in
                // VoiceOver: step an hour at a time.
                let current = scrubbedHour.flatMap { hours.firstIndex(of: $0) } ?? 0
                let next = direction == .increment ? min(current + 1, hours.count - 1) : max(current - 1, 0)
                scrubDate = next == 0 ? nil : hours[next].date
            }

            caption
        }
    }

    @ViewBuilder
    private var caption: some View {
        if let hour = scrubbedHour {
            Text(label(for: hour))
                .font(.footnote.weight(.semibold))
                .transition(.opacity)
        } else {
            Label("Drag to see the day ahead", systemImage: "hand.draw")
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.65))
        }
    }

    /// e.g. "Sat 9 PM · 62° · Rain"
    private func label(for hour: HourWeather) -> String {
        let when = hour.date.formatted(Date.FormatStyle(timeZone: timeZone).weekday(.abbreviated).hour())
        return "\(when) · \(settings.temp(hour.temperature)) · \(hour.condition.description)"
    }
}
