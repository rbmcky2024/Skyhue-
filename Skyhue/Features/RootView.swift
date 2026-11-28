import SwiftUI

/// Swipeable pages (My Location + saved cities) with floating Liquid Glass controls.
struct RootView: View {
    @Environment(PlacesStore.self) private var places
    @Environment(LocationManager.self) private var location
    @Environment(WeatherStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    private enum Sheet: Identifiable {
        case cities, addCity
        var id: Self { self }
    }

    @State private var selection: String = WeatherPage.currentID
    @State private var sheet: Sheet?

    private var pages: [WeatherPage] {
        var result: [WeatherPage] = []
        if !location.isDenied {
            result.append(WeatherPage(
                id: WeatherPage.currentID,
                title: location.placeName ?? "My Location",
                location: location.location,
                timeZone: location.timeZone ?? .current,
                isCurrentLocation: true))
        }
        result += places.places.map {
            WeatherPage(id: $0.id.uuidString, title: $0.name, location: $0.location,
                        timeZone: $0.timeZone, isCurrentLocation: false)
        }
        return result
    }

    var body: some View {
        let pages = self.pages
        ZStack(alignment: .bottom) {
            if pages.isEmpty {
                ZStack {
                    SkyBackground(theme: .partlyCloudy, isDaylight: true)
                    MessageView(
                        symbol: "cloud.sun.fill",
                        title: "Welcome to Skyhue Weather",
                        message: "Location access is off, so add a city to see its forecast. You can turn location on any time in Settings.",
                        buttonTitle: "Add a City") {
                        sheet = .addCity
                    }
                }
            } else {
                // Pages run edge to edge; the real safe-area insets are passed down so content stays clear of the notch.
                GeometryReader { proxy in
                    TabView(selection: $selection) {
                        ForEach(pages) { page in
                            WeatherPageView(page: page).tag(page.id)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .environment(\.pageInsets, proxy.safeAreaInsets)
                    .environment(\.activePageID, selection)
                    .ignoresSafeArea()
                }

                floatingControls(pages: pages)
            }
        }
        .fullScreenCover(item: $sheet) { sheet in
            // The city list and everything opened from it sit on the sky of the page you were looking at.
            let snapshot = store.snapshot(for: selection)
            Group {
                switch sheet {
                case .cities:
                    CitiesView(selection: $selection)
                case .addCity:
                    CitiesView(selection: $selection, startSearching: true)
                }
            }
            .skySheet(theme: snapshot.map { SkyTheme(symbolName: $0.displaySymbolName) } ?? .partlyCloudy,
                      isDaylight: snapshot?.current.isDaylight ?? true,
                      sun: SunTimes(snapshot?.daily.first))
        }
        .onAppear { location.start() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { location.start() }
        }
        .onChange(of: pages.map(\.id)) { _, ids in
            if !ids.contains(selection), let first = ids.first { selection = first }
        }
    }

    // MARK: Floating controls

    private func floatingControls(pages: [WeatherPage]) -> some View {
        // Add on the left, page dots in the middle, city list on the right.
        HStack(alignment: .center) {
            glassButton("plus", label: "Add location") { sheet = .addCity }

            Spacer(minLength: 12)

            pageDots(pages: pages)

            Spacer(minLength: 12)

            glassButton("list.bullet", label: "Cities") { sheet = .cities }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private func glassButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .contentShape(Circle())
        }
        .floatingGlass(in: Circle(), interactive: true)
        .accessibilityLabel(label)
    }

    private func pageDots(pages: [WeatherPage]) -> some View {
        HStack(spacing: 8) {
            ForEach(pages) { page in
                Group {
                    if page.isCurrentLocation {
                        Image(systemName: "location.fill")
                            .font(.system(size: 9, weight: .bold))
                    } else {
                        Circle().frame(width: 7, height: 7)
                    }
                }
                .foregroundStyle(.white.opacity(page.id == selection ? 1 : 0.4))
                .onTapGesture { withAnimation { selection = page.id } }
                .accessibilityLabel(page.title)
            }
        }
        .padding(.horizontal, 22)
        .frame(height: 52)
        .floatingGlass(in: Capsule())
    }
}

extension EnvironmentValues {
    /// Safe-area insets of the screen, for content inside the edge-to-edge pager.
    @Entry var pageInsets = EdgeInsets()
}
