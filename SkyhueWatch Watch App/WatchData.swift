//
//  WatchData.swift
//  SkyhueWatch Watch App
//
//  Places (synced from the iPhone plus this watch's own location) and the plumbing that feeds them in.
//

import Foundation
import CoreLocation
import Observation
import WatchConnectivity
import WidgetKit

/// One place to show a forecast for: this watch's location, or a city saved on the iPhone.
struct WatchPlace: Identifiable, Hashable {
    let id: String
    let name: String
    let latitude: Double
    let longitude: Double
    let timeZoneID: String?
    let isCurrent: Bool

    var location: CLLocation { CLLocation(latitude: latitude, longitude: longitude) }
    var timeZone: TimeZone { timeZoneID.flatMap(TimeZone.init(identifier:)) ?? .current }
}

/// Saved cities and the unit preference, received from the iPhone over WatchConnectivity and cached locally.
@Observable
final class WatchStore: NSObject, WCSessionDelegate {
    private static let placesKey = "syncedPlaces"
    private static let unitKey = "unitChoice"
    static let suiteName = "group.com.rkbcreative.Skyhue"

    private(set) var places: [WatchPlace] = []
    private(set) var unitChoice = "system"
    /// The color scheme chosen in the iPhone app (Classic, Rose, ...).
    private(set) var skyPalette = "classic"

    var imperial: Bool {
        switch unitChoice {
        case "fahrenheit": true
        case "celsius": false
        default: Locale.current.measurementSystem == .us
        }
    }

    override init() {
        super.init()
        let defaults = UserDefaults.standard
        unitChoice = defaults.string(forKey: Self.unitKey) ?? "system"
        skyPalette = defaults.string(forKey: "skyPalette") ?? "classic"
        places = Self.parse(defaults.array(forKey: Self.placesKey) as? [[String: Any]] ?? [])

        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    private static func parse(_ raw: [[String: Any]]) -> [WatchPlace] {
        raw.compactMap { item in
            guard let id = item["id"] as? String, let name = item["name"] as? String,
                  let lat = item["lat"] as? Double, let lon = item["lon"] as? Double else { return nil }
            let tz = (item["tz"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            return WatchPlace(id: id, name: name, latitude: lat, longitude: lon, timeZoneID: tz, isCurrent: false)
        }
    }

    private func apply(_ context: [String: Any]) {
        let defaults = UserDefaults.standard
        if let raw = context["places"] as? [[String: Any]] {
            defaults.set(raw, forKey: Self.placesKey)
            places = Self.parse(raw)
        }
        if let unit = context["unitChoice"] as? String {
            defaults.set(unit, forKey: Self.unitKey)
            unitChoice = unit
        }
        if let palette = context["skyPalette"] as? String {
            defaults.set(palette, forKey: "skyPalette")
            skyPalette = palette
        }
    }

    /// Tells the complication (a separate process) which place to show, via the watch's App Group.
    func publishForComplication(_ place: WatchPlace?) {
        guard let shared = UserDefaults(suiteName: Self.suiteName) else { return }
        if let place {
            shared.set(["name": place.name, "lat": place.latitude, "lon": place.longitude,
                        "isCurrent": place.isCurrent, "tz": place.timeZoneID ?? ""], forKey: "place")
        } else {
            shared.removeObject(forKey: "place")
        }
        shared.set(unitChoice, forKey: Self.unitKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: WCSessionDelegate

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        let context = session.receivedApplicationContext
        guard !context.isEmpty else { return }
        Task { @MainActor in self.apply(context) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in self.apply(applicationContext) }
    }
}

/// This watch's own location, used for the "My Location" page.
@Observable
final class WatchLocation: NSObject, CLLocationManagerDelegate {
    private(set) var authorization: CLAuthorizationStatus
    private(set) var location: CLLocation?
    private(set) var placeName: String?
    private(set) var timeZone: TimeZone?

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private let geocoder = CLGeocoder()

    override init() {
        authorization = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    var currentPlace: WatchPlace? {
        guard let location else { return nil }
        return WatchPlace(id: "current", name: placeName ?? "My Location",
                          latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
                          timeZoneID: timeZone?.identifier, isCurrent: true)
    }

    func start() {
        switch authorization {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        default: break
        }
    }

    private func update(with newLocation: CLLocation) {
        // Ignore tiny movements so the forecast isn't refetched constantly.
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
            }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorization = status
            if status == .authorizedWhenInUse || status == .authorizedAlways { self.manager.requestLocation() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor in self.update(with: latest) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Transient failures from requestLocation(); the next foreground retry handles it.
    }
}
