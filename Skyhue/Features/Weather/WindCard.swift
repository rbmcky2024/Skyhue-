import SwiftUI
import WeatherKit

/// Full-width wind card: speed / gusts / direction rows beside a compass dial, like Apple Weather.
struct WindCard: View {
    let current: CurrentWeather

    @Environment(AppSettings.self) private var settings

    var body: some View {
        let wind = current.wind
        let speed = settings.speed(wind.speed)
        let degrees = wind.direction.converted(to: .degrees).value
        let compass = wind.compassDirection.abbreviation

        GlassCard(title: "Wind", systemImage: "wind") {
            HStack(spacing: 16) {
                VStack(spacing: 0) {
                    row("Wind", "\(speed.value) \(speed.unit)")
                    if let gust = wind.gust {
                        Divider().overlay(.white.opacity(0.2))
                        row("Gusts", "\(settings.speed(gust).value) \(speed.unit)")
                    }
                    Divider().overlay(.white.opacity(0.2))
                    row("Direction", "\(Int(degrees.rounded()))° \(compass)")
                }

                WindDial(degrees: degrees, speed: speed.value, unit: speed.unit)
                    .frame(width: 136, height: 136)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Wind \(speed.value) \(speed.unit) from the \(compass)")
    }

    private func row(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline).foregroundStyle(.white.opacity(0.7))
            Text(value).font(.title3.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }
}

/// Tick-marked compass with the speed in the middle and a needle pointing to where the wind comes from.
private struct WindDial: View {
    let degrees: Double
    let speed: String
    let unit: String

    private let cardinals = ["N", "E", "S", "W"]

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                // Ticks every 5°, skipping the spots where the cardinal letters sit.
                ForEach(0..<72, id: \.self) { i in
                    if i % 18 != 0 {
                        Rectangle()
                            .fill(.white.opacity(i % 2 == 0 ? 0.55 : 0.3))
                            .frame(width: 1, height: i % 2 == 0 ? 8 : 5)
                            .offset(y: -(size / 2 - 5))
                            .rotationEffect(.degrees(Double(i) * 5))
                    }
                }

                ForEach(cardinals.indices, id: \.self) { i in
                    Text(cardinals[i])
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .rotationEffect(.degrees(-Double(i) * 90)) // keep letters upright
                        .offset(y: -(size / 2 - 11))
                        .rotationEffect(.degrees(Double(i) * 90))
                }

                // Needle from the center ring out to the bearing the wind is coming from.
                VStack(spacing: 0) {
                    Circle().fill(.white).frame(width: 8, height: 8)
                    Rectangle().fill(.white).frame(width: 2, height: 22)
                    Spacer(minLength: 0)
                }
                .frame(height: size - 44)
                .rotationEffect(.degrees(degrees))

                VStack(spacing: 0) {
                    Text(speed).font(.system(size: 30, weight: .medium))
                    Text(unit).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                }
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}
