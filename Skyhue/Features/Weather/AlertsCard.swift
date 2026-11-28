import SwiftUI
import WeatherKit

/// Severe-weather alerts for the location. Each row links to the issuing authority's details page.
struct AlertsCard: View {
    let alerts: [WeatherAlert]

    @Environment(\.openURL) private var openURL

    var body: some View {
        GlassCard(title: alerts.count == 1 ? "Weather alert" : "Weather alerts",
                  systemImage: "exclamationmark.triangle.fill") {
            VStack(spacing: 0) {
                ForEach(Array(alerts.enumerated()), id: \.offset) { index, alert in
                    Button {
                        openURL(alert.detailsURL)
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Circle()
                                .fill(color(for: alert.severity))
                                .frame(width: 10, height: 10)
                                .padding(.top, 6)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(alert.summary).font(.headline)
                                Text([alert.region, alert.source].compactMap { $0 }.joined(separator: " · "))
                                    .font(.footnote)
                                    .foregroundStyle(.white.opacity(0.7))
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.5))
                                .padding(.top, 4)
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(alert.severity.accessibilityDescription), \(alert.summary)")

                    if index < alerts.count - 1 {
                        Divider().overlay(.white.opacity(0.2))
                    }
                }
            }
        }
    }

    private func color(for severity: WeatherSeverity) -> Color {
        switch severity {
        case .extreme: Color(hex: 0xFF453A)
        case .severe: Color(hex: 0xFF9F0A)
        case .moderate: Color(hex: 0xFFD60A)
        default: Color(hex: 0x8FD3FF)
        }
    }
}
