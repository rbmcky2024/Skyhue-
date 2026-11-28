import SwiftUI

/// Apple requires the Apple Weather mark and a link to its data sources wherever WeatherKit data is shown.
struct AttributionFooter: View {
    @Environment(WeatherStore.self) private var store

    var body: some View {
        if let attribution = store.attribution {
            VStack(spacing: 6) {
                AsyncImage(url: attribution.combinedMarkDarkURL) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    Text(" Weather").font(.footnote.weight(.semibold))
                }
                .frame(height: 14)

                Link("Other data sources", destination: attribution.legalPageURL)
                    .font(.footnote)
                    .underline()
            }
            .foregroundStyle(.white.opacity(0.8))
            .frame(maxWidth: .infinity)
        }
    }
}
