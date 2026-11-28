import SwiftUI

@main
struct SkyhueApp: App {
    @State private var places = PlacesStore()
    @State private var location = LocationManager()
    @State private var weather = WeatherStore()
    @State private var settings = AppSettings()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        WatchSync.shared.activate()
        NotificationService.installDelegate()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(places)
                .environment(location)
                .environment(weather)
                .environment(settings)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { _, phase in
            // Queue the next background check as the app leaves the foreground.
            if phase == .background { NotificationService.scheduleRefresh() }
        }
        .backgroundTask(.appRefresh(NotificationService.refreshTaskID)) {
            await NotificationService.handleRefresh()
        }
    }
}
