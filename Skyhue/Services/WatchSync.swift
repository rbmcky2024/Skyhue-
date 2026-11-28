import Foundation
import WatchConnectivity

/// Sends the saved cities and unit preference to the Apple Watch app.
/// The watch fetches its own weather; it only needs to know which places to show.
final class WatchSync: NSObject, WCSessionDelegate {
    static let shared = WatchSync()

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Pushes the latest state. The system delivers it when the watch next wakes, replacing any older one.
    func push() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }

        let places: [[String: Any]] = PlacesStore.loadSaved().map {
            ["id": $0.id.uuidString, "name": $0.name, "lat": $0.latitude, "lon": $0.longitude,
             "tz": $0.timeZoneID ?? ""]
        }
        let context: [String: Any] = [
            "places": places,
            "unitChoice": UserDefaults.standard.string(forKey: "unitChoice") ?? "system",
            "skyPalette": UserDefaults.standard.string(forKey: "skyPalette") ?? "classic",
        ]
        try? session.updateApplicationContext(context)
    }

    // MARK: WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                 error: Error?) {
        if activationState == .activated { push() }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        // Happens when the user switches watches; reactivate for the new one.
        session.activate()
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        push()
    }
}
