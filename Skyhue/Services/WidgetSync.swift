import Foundation
import WidgetKit

/// Shares the place and unit preference with the widget extension through the App Group.
/// The widget fetches its own WeatherKit data; it only needs to know where.
enum WidgetSync {
    static let suiteName = "group.com.rkbcreative.Skyhue"

    /// Writes the widget's place (My Location if known, else the first saved city) and reloads timelines.
    static func publish() {
        guard let shared = UserDefaults(suiteName: suiteName) else { return }

        var place: [String: Any]?
        if let home = LocationManager.lastKnown() {
            place = ["name": home.name ?? "My Location",
                     "lat": home.location.coordinate.latitude,
                     "lon": home.location.coordinate.longitude,
                     "isCurrent": true]
        } else if let first = PlacesStore.loadSaved().first {
            place = ["name": first.name, "lat": first.latitude, "lon": first.longitude, "isCurrent": false,
                     "tz": first.timeZoneID ?? ""]
        }

        shared.set(place, forKey: "place")
        shared.set(UserDefaults.standard.string(forKey: "unitChoice") ?? "system", forKey: "unitChoice")
        shared.set(UserDefaults.standard.string(forKey: "skyPalette") ?? "classic", forKey: "skyPalette")
        WidgetCenter.shared.reloadAllTimelines()

        // Same triggers (cities, location, units) also matter to the Watch app.
        WatchSync.shared.push()
    }
}
