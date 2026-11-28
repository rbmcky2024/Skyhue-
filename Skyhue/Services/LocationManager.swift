import Foundation
import CoreLocation
import Observation

/// Wraps CLLocationManager. Asks only for "When In Use" access and approximate accuracy,
/// which is all a weather app needs.
@MainActor
@Observable
final class LocationManager: NSObject, CLLocationManagerDelegate {
    private(set) var authorization: CLAuthorizationStatus
    private(set) var location: CLLocation?
    private(set) var placeName: String?
    private(set) var timeZone: TimeZone?

    @ObservationIgnored private let manager: CLLocationManager
    @ObservationIgnored private let geocoder = CLGeocoder()

    override init() {
        let m = CLLocationManager()
        manager = m
        authorization = m.authorizationStatus
        super.init()
        m.delegate = self
        m.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    var isAuthorized: Bool {
        authorization == .authorizedWhenInUse || authorization == .authorizedAlways
    }

    var isDenied: Bool {
        authorization == .denied || authorization == .restricted
    }

    /// Call on launch and when the app returns to the foreground.
    func start() {
        switch authorization {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        default: break
        }
    }

    private func update(with newLocation: CLLocation) {
        // Ignore tiny movements so we don't refetch weather constantly.
        if let old = location, old.distance(from: newLocation) < 1_000, placeName != nil { return }
        location = newLocation
        geocoder.cancelGeocode()
        geocoder.reverseGeocodeLocation(newLocation) { [weak self] placemarks, _ in
            let mark = placemarks?.first
            let name = mark?.locality ?? mark?.subAdministrativeArea ?? mark?.administrativeArea ?? mark?.name
            let tz = mark?.timeZone
            Task { @MainActor in
                self?.placeName = name
                self?.timeZone = tz
                Self.saveLastKnown(newLocation, name: name)
            }
        }
    }

    // MARK: Last known place (for background checks, which can't request a fresh fix)

    private static let lastKnownKey = "lastKnownLocation.v1"

    private static func saveLastKnown(_ location: CLLocation, name: String?) {
        var info: [String: Any] = ["lat": location.coordinate.latitude, "lon": location.coordinate.longitude]
        if let name { info["name"] = name }
        UserDefaults.standard.set(info, forKey: lastKnownKey)
        WidgetSync.publish()
    }

    /// The most recent "My Location" fix, available without a running location manager.
    nonisolated static func lastKnown() -> (location: CLLocation, name: String?)? {
        guard let info = UserDefaults.standard.dictionary(forKey: lastKnownKey),
              let lat = info["lat"] as? Double, let lon = info["lon"] as? Double else { return nil }
        return (CLLocation(latitude: lat, longitude: lon), info["name"] as? String)
    }

    // MARK: CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorization = status
            if self.isAuthorized { self.manager.requestLocation() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor in self.update(with: latest) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // requestLocation() reports transient failures here; the next foreground retry handles it.
    }
}
