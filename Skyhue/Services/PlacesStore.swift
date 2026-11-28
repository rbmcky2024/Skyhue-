import Foundation
import Observation

/// The user's saved cities, persisted to UserDefaults.
@Observable
final class PlacesStore {
    private static let key = "savedPlaces.v1"

    var places: [SavedPlace] {
        didSet { save() }
    }

    init() {
        places = Self.loadSaved()
    }

    /// Reads the saved list straight from disk (used by background checks that have no store instance).
    static func loadSaved() -> [SavedPlace] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([SavedPlace].self, from: data) else { return [] }
        return decoded
    }

    /// The saved place at (nearly) the same spot, if any.
    func existing(near place: SavedPlace) -> SavedPlace? {
        places.first {
            abs($0.latitude - place.latitude) < 0.02 && abs($0.longitude - place.longitude) < 0.02
        }
    }

    /// Adds a place unless one already exists at (nearly) the same spot. Returns the stored place.
    @discardableResult
    func add(_ place: SavedPlace) -> SavedPlace {
        if let existing = existing(near: place) { return existing }
        places.append(place)
        return place
    }

    func remove(atOffsets offsets: IndexSet) {
        places.remove(atOffsets: offsets)
    }

    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        places.move(fromOffsets: source, toOffset: destination)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(places) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
        WidgetSync.publish()
    }
}
