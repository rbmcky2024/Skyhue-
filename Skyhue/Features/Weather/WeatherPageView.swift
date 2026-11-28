import SwiftUI
import CoreLocation
import WeatherKit

/// One full-screen page: background + loading/error/forecast content for a location.
struct WeatherPageView: View {
    let page: WeatherPage

    @Environment(WeatherStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.activePageID) private var activePageID

    /// While the time scrubber is held, the moment being previewed; nil means now.
    @State private var scrubDate: Date?

    var body: some View {
        let snapshot = store.snapshot(for: page.id)
        // The sky follows the scrubbed hour's forecast, otherwise the current conditions.
        let scrubHour = snapshot?.scrubHour(at: scrubDate)
        let theme = scrubHour.map { SkyTheme(symbolName: $0.symbolName) }
            ?? snapshot.map { SkyTheme(symbolName: $0.displaySymbolName) } ?? .partlyCloudy
        let isDaylight = scrubHour?.isDaylight ?? snapshot?.current.isDaylight ?? true

        ZStack {
            if let snapshot {
                SkyBackground(theme: theme, isDaylight: isDaylight,
                              sun: SunTimes(snapshot.daily.first), time: scrubDate,
                              playsHaptics: activePageID == page.id && scrubDate == nil)
                    .transition(.opacity)
            } else {
                SkyBackground(theme: .partlyCloudy, isDaylight: true)
            }

            content(snapshot: snapshot)
        }
        // Cards pick up the sky's tint and weather (raindrops, frost).
        .environment(\.skyTheme, theme)
        .environment(\.skyIsDaylight, isDaylight)
        .animation(.easeInOut(duration: 0.6), value: snapshot?.displaySymbolName)
        .task(id: taskKey) {
            await load(force: false)
            // Keep the page we're looking at current while the app stays open.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(150))
                if activePageID == page.id && scenePhase == .active { await load(force: false) }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await load(force: false) } }
        }
    }

    @ViewBuilder
    private func content(snapshot: WeatherSnapshot?) -> some View {
        if let snapshot {
            WeatherContentView(page: page, snapshot: snapshot, scrubDate: $scrubDate) {
                await load(force: true)
            }
        } else if page.location == nil {
            MessageView(
                symbol: "location.circle",
                title: "Finding your location…",
                message: "Hang tight while we get local weather.")
        } else if case .failed(let message) = store.states[page.id] {
            MessageView(symbol: "exclamationmark.icloud", title: "Weather unavailable", message: message) {
                Task { await load(force: true) }
            }
        } else {
            ProgressView().controlSize(.large).tint(.white)
        }
    }

    private var taskKey: String {
        guard let loc = page.location else { return page.id }
        return "\(page.id)-\(Int(loc.coordinate.latitude * 100))-\(Int(loc.coordinate.longitude * 100))"
    }

    private func load(force: Bool) async {
        guard let location = page.location else { return }
        await store.refresh(key: page.id, location: location, force: force)
    }
}

struct MessageView: View {
    let symbol: String
    let title: String
    let message: String
    var buttonTitle = "Try Again"
    var retry: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 52, weight: .light))
            Text(title).font(.title3.weight(.semibold))
            Text(message)
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.75))
            if let retry {
                Button(buttonTitle, action: retry)
                    .buttonStyle(.borderedProminent)
                    .tint(.white.opacity(0.25))
                    .padding(.top, 6)
            }
        }
        .foregroundStyle(.white)
        .padding(32)
    }
}
