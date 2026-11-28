import SwiftUI
import CoreLocation

/// Current US AQI from Open-Meteo's free air-quality API (WeatherKit has no air-quality data).
enum AirQualityService {
    private struct Response: Decodable {
        struct Current: Decodable { let us_aqi: Int? }
        let current: Current
    }

    static func currentAQI(for location: CLLocation) async -> Int? {
        let lat = location.coordinate.latitude
        let lon = location.coordinate.longitude
        guard let url = URL(string:
                "https://air-quality-api.open-meteo.com/v1/air-quality?latitude=\(lat)&longitude=\(lon)&current=us_aqi"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let response = try? JSONDecoder().decode(Response.self, from: data) else { return nil }
        return response.current.us_aqi
    }
}

/// Big AQI number, category, and a scale with a marker, like Apple Weather's Air Quality card.
struct AirQualityCard: View {
    let page: WeatherPage

    @State private var aqi: Int?

    private static let scaleMax = 300.0
    private static let scale: [Color] = [
        Color(hex: 0x4CD964), Color(hex: 0xF6D84B), Color(hex: 0xFF9C3A),
        Color(hex: 0xFF453A), Color(hex: 0xAF52DE), Color(hex: 0x8E1B2D),
    ]

    var body: some View {
        // Hidden until data arrives (or if the service has none for this spot).
        if let aqi {
            GlassCard(title: "Air quality", systemImage: "aqi.medium") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(aqi)").font(.system(size: 44, weight: .regular))
                    Text(category(aqi)).font(.title3.weight(.semibold))

                    GeometryReader { geo in
                        let x = min(max(Double(aqi) / Self.scaleMax, 0), 1) * geo.size.width
                        ZStack(alignment: .leading) {
                            Capsule().fill(LinearGradient(colors: Self.scale,
                                                          startPoint: .leading, endPoint: .trailing))
                            Circle()
                                .fill(.white)
                                .overlay(Circle().stroke(.black.opacity(0.3), lineWidth: 1.5))
                                .frame(width: 9, height: 9)
                                .offset(x: min(max(x - 4.5, 0), geo.size.width - 9))
                        }
                    }
                    .frame(height: 6)
                    .padding(.vertical, 4)

                    Text(advice(aqi)).font(.subheadline)
                }
            }
            .accessibilityElement(children: .combine)
        } else {
            Color.clear.frame(height: 0)
                .task(id: page.id) { await load() }
        }
    }

    private func load() async {
        guard let location = page.location else { return }
        aqi = await AirQualityService.currentAQI(for: location)
    }

    private func category(_ value: Int) -> String {
        switch value {
        case ..<51: "Good"
        case ..<101: "Moderate"
        case ..<151: "Unhealthy for Sensitive Groups"
        case ..<201: "Unhealthy"
        case ..<301: "Very Unhealthy"
        default: "Hazardous"
        }
    }

    private func advice(_ value: Int) -> String {
        switch value {
        case ..<51: "Air quality index is \(value). Air quality is satisfactory and poses little or no risk."
        case ..<101: "Air quality index is \(value). Unusually sensitive people should consider limiting prolonged outdoor exertion."
        case ..<151: "Air quality index is \(value). People with respiratory or heart conditions, children and older adults should limit outdoor exertion."
        case ..<201: "Air quality index is \(value). Everyone may begin to experience health effects; limit prolonged outdoor exertion."
        default: "Air quality index is \(value). Health warnings of emergency conditions. Avoid outdoor activity."
        }
    }
}
