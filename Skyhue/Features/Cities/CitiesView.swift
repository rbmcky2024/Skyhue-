import SwiftUI
import CoreLocation

/// Saved-cities list with search to add new ones, plus the units setting.
struct CitiesView: View {
    @Binding var selection: String
    /// Opens with the search field active (used by the "+" button).
    var startSearching = false

    @Environment(PlacesStore.self) private var places
    @Environment(LocationManager.self) private var location
    @Environment(WeatherStore.self) private var weather
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.skyTheme) private var skyTheme
    @Environment(\.skyIsDaylight) private var skyIsDaylight
    @Environment(\.skySun) private var skySun

    @State private var search = CitySearch()
    @State private var isAdding = false
    @State private var isSearching = false
    @State private var didApplyInitialSearch = false
    @State private var showingSettings = false

    var body: some View {
        @Bindable var search = search

        NavigationStack {
            List {
                if search.query.isEmpty {
                    if !isSearching { savedSection }
                    suggestionsSection
                } else {
                    resultsSection
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden) // the sky behind the sheet shows through
            .fontDesign(.rounded)
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationTitle("Weather")
            .searchable(text: $search.query, isPresented: $isSearching,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search for a city")
            .onAppear {
                if startSearching && !didApplyInitialSearch {
                    didApplyInitialSearch = true
                    isSearching = true
                }
            }
            .fullScreenCover(isPresented: $showingSettings) {
                SettingsView().skySheet(theme: skyTheme, isDaylight: skyIsDaylight, sun: skySun)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
                // Full-screen pages have no swipe-down, so the list needs its own way out.
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close")
                }
                ToolbarItem(placement: .topBarLeading) {
                    if !places.places.isEmpty { EditButton() }
                }
            }
            .overlay {
                if isAdding { ProgressView().controlSize(.large) }
            }
        }
    }

    // MARK: Saved

    @ViewBuilder
    private var savedSection: some View {
        if location.isDenied {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } label: {
                Label("Turn on Location for local weather", systemImage: "location.slash")
                    .font(.subheadline)
            }
            .listRowBackground(Color.clear)
        } else {
            cityRow(id: WeatherPage.currentID,
                    title: "My Location",
                    subtitle: location.placeName ?? "Locating…",
                    timeZone: location.timeZone ?? .current)
        }

        ForEach(places.places) { place in
            cityRow(id: place.id.uuidString, title: place.name, subtitle: nil, timeZone: place.timeZone)
        }
        .onDelete { places.remove(atOffsets: $0) }
        .onMove { places.move(fromOffsets: $0, toOffset: $1) }
    }

    private func cityRow(id: String, title: String, subtitle: String?, timeZone: TimeZone) -> some View {
        let snapshot = weather.snapshot(for: id)
        return Button {
            selection = id
            dismiss()
        } label: {
            ZStack {
                if let snapshot {
                    SkyBackground(theme: SkyTheme(symbolName: snapshot.displaySymbolName),
                                  isDaylight: snapshot.current.isDaylight,
                                  sun: SunTimes(snapshot.daily.first))
                } else {
                    SkyBackground(theme: .partlyCloudy, isDaylight: true)
                }

                // Shade over the sky so the white text reads on any weather. Cloudy, snowy and rainy
                // skies are pale, and white on pale was close to invisible.
                LinearGradient(colors: [.black.opacity(0.22), .black.opacity(0.38)],
                               startPoint: .top, endPoint: .bottom)

                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.title2.weight(.bold))
                        Text(subtitle ?? Date().formatted(Date.FormatStyle(timeZone: timeZone).hour().minute()))
                            .font(.subheadline.weight(.medium))
                        Spacer(minLength: 8)
                        if let snapshot {
                            Text(snapshot.displayConditionText).font(.subheadline.weight(.medium))
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        if let snapshot {
                            Text(settings.temp(snapshot.current.temperature))
                                .font(.system(size: 48, weight: .light))
                            Spacer(minLength: 0)
                            if let day = snapshot.daily.first {
                                Text("H:\(settings.temp(day.highTemperature))  L:\(settings.temp(day.lowTemperature))")
                                    .font(.subheadline.weight(.medium))
                            }
                        } else {
                            Text("--°").font(.system(size: 48, weight: .light))
                        }
                    }
                }
                .padding(16)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
            }
            .frame(height: 118)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
        .task {
            // Warm the cache so each row shows a temperature.
            if let loc = id == WeatherPage.currentID ? location.location
                : places.places.first(where: { $0.id.uuidString == id })?.location {
                await weather.refresh(key: id, location: loc)
            }
        }
    }

    // MARK: Suggestions

    /// Popular cities not yet saved; tapping adds one and keeps the sheet open for adding more.
    @ViewBuilder
    private var suggestionsSection: some View {
        let available = SuggestedCities.all.filter { places.existing(near: $0) == nil }
        if !available.isEmpty {
            Section {
                // A few small tappable chips that wrap across the screen: far calmer than a card per city.
                FlowLayout(spacing: 8) {
                    ForEach(available) { city in
                        Button {
                            places.add(city)
                        } label: {
                            HStack(spacing: 6) {
                                Text(city.name).font(.subheadline.weight(.semibold))
                                Image(systemName: "plus").font(.caption.weight(.bold)).opacity(0.7)
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(.white.opacity(0.14), in: Capsule())
                            .overlay(Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 0.8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Add \(city.name), \(city.subtitle)")
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .animation(.snappy, value: available.count)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 14, trailing: 20))
            } header: {
                Text("Popular cities").foregroundStyle(.white.opacity(0.8))
            }
        }
    }

    // MARK: Search results

    @ViewBuilder
    private var resultsSection: some View {
        if search.results.isEmpty {
            Text("No matches yet")
                .foregroundStyle(.white.opacity(0.7))
                .listRowBackground(Color.clear)
        }
        ForEach(search.results) { result in
            Button {
                Task { await add(result) }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(result.title).font(.body.weight(.medium))
                    if !result.subtitle.isEmpty {
                        Text(result.subtitle).font(.footnote).foregroundStyle(.white.opacity(0.7))
                    }
                }
                .foregroundStyle(.white)
            }
            .listRowBackground(rowCard)
            .listRowInsets(EdgeInsets(top: 12, leading: 32, bottom: 12, trailing: 32))
            .listRowSeparator(.hidden)
        }
    }

    /// A quiet rounded row behind a search result: no raindrops or frost, so the list stays readable.
    private var rowCard: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(.white.opacity(0.12))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.white.opacity(0.2), lineWidth: 0.8))
            .padding(.horizontal, 16)
            .padding(.vertical, 3)
    }

    private func add(_ result: CitySearch.Result) async {
        isAdding = true
        defer { isAdding = false }
        guard let place = await search.resolve(result) else { return }
        let stored = places.add(place)
        search.query = ""
        selection = stored.id.uuidString
        dismiss()
    }
}
