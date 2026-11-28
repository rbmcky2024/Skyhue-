import SwiftUI
import WeatherKit

/// A single plain-language tip for right now, like "Rain starts in about 12 min. Grab an umbrella."
struct Advice: Equatable {
    let symbol: String
    let text: String
}

enum WeatherAdvice {
    /// Picks the most useful tip for the moment, or nil when there's nothing worth saying.
    /// Checked in priority order: alerts, imminent rain, rain later, temperature extremes, sun, wind, then "nice out".
    static func make(snapshot: WeatherSnapshot, settings: AppSettings, timeZone: TimeZone) -> Advice? {
        let current = snapshot.current
        let hourStyle = Date.FormatStyle(timeZone: timeZone).hour()
        let now = Date()

        // 1. An active alert outranks everything.
        if let alert = snapshot.alerts.first {
            return Advice(symbol: "exclamationmark.triangle.fill", text: "\(alert.summary). See the alert below.")
        }

        // 2. Rain or snow about to start or stop, from the minute-by-minute forecast.
        let minutes = snapshot.minutes
        if minutes.count > 1 {
            let wet = minutes.indices.filter { minutes[$0].intensityMMPerHour > 0.1 }
            if let first = wet.first, let last = wet.last {
                let types = Set(wet.map { minutes[$0].precipitation })
                let isSnow = types == [.snow]
                let word = isSnow ? "Snow" : types == [.rain] ? "Rain" : "Precipitation"
                let symbol = isSnow ? "snowflake" : "umbrella.fill"
                if first == 0 && last < minutes.count - 1 {
                    return Advice(symbol: symbol, text: "\(word) stops in about \(last + 1) min.")
                } else if first == 0 {
                    return Advice(symbol: symbol, text: "\(word) for at least the next hour. Take an umbrella.")
                } else {
                    return Advice(symbol: symbol, text: "\(word) starts in about \(first) min. Grab an umbrella.")
                }
            }
        }

        // 3. Rain or snow likely later today.
        if let hour = snapshot.hourly.first(where: {
            $0.date > now && $0.date < now.addingTimeInterval(12 * 3_600) && $0.precipitationChance >= 0.5
        }) {
            let isSnow = hour.precipitation == .snow
            return Advice(symbol: isSnow ? "snowflake" : "umbrella.fill",
                          text: "\(isSnow ? "Snow" : "Rain") likely around \(hour.date.formatted(hourStyle)). "
                              + (isSnow ? "Dress warm." : "Take an umbrella."))
        }

        // 4. Temperature extremes, judged by how it feels.
        let feelsF = current.apparentTemperature.converted(to: .fahrenheit).value
        let feels = settings.temp(current.apparentTemperature)
        if feelsF >= 95 {
            return Advice(symbol: "thermometer.sun.fill", text: "Feels like \(feels). Stay hydrated and limit time outside.")
        }
        if feelsF <= 20 {
            return Advice(symbol: "thermometer.snowflake", text: "Bitter cold, feels like \(feels). Cover up.")
        }
        if feelsF <= 32 {
            return Advice(symbol: "snowflake", text: "Freezing out. Wear a warm coat.")
        }
        if feelsF <= 55 {
            return Advice(symbol: "wind", text: "Chilly, feels like \(feels). Bring a jacket.")
        }

        // 5. Strong sun.
        if current.isDaylight, current.uvIndex.value >= 6 {
            return Advice(symbol: "sun.max.fill",
                          text: "UV is \(current.uvIndex.category.description.lowercased()). Wear sunscreen.")
        }

        // 6. Wind.
        let mph = current.wind.speed.converted(to: .milesPerHour).value
        if mph >= 25 {
            let speed = settings.speed(current.wind.speed)
            return Advice(symbol: "wind", text: "Windy at \(speed.value) \(speed.unit). Hold on to your hat.")
        }

        // 7. Nothing to warn about, and it's pleasant.
        let chanceToday = snapshot.daily.first?.precipitationChance ?? 0
        if (60...82).contains(feelsF), mph < 15, chanceToday < 0.2 {
            return Advice(symbol: "figure.walk",
                          text: current.isDaylight ? "Nice out. A good time to be outside." : "A pleasant evening.")
        }
        return nil
    }
}

/// The tip, shown under the temperature on the main screen.
struct AdviceBanner: View {
    let advice: Advice

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: advice.symbol)
                .symbolRenderingMode(.multicolor)
                .font(.subheadline)
            Text(advice.text)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.ultraThinMaterial.opacity(0.9), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.15), lineWidth: 0.5))
        .padding(.horizontal, 8)
        .accessibilityElement(children: .combine)
    }
}
