import Foundation
import MapKit
import Observation

/// City autocomplete backed by MKLocalSearchCompleter (no API key needed).
@MainActor
@Observable
final class CitySearch: NSObject, MKLocalSearchCompleterDelegate {
    struct Result: Identifiable {
        let id = UUID()
        let title: String
        let subtitle: String
        let completion: MKLocalSearchCompletion
    }

    private(set) var results: [Result] = []

    var query = "" {
        didSet {
            let trimmed = query.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                results = []
                completer.cancel()
            } else {
                completer.queryFragment = trimmed
            }
        }
    }

    @ObservationIgnored private let completer: MKLocalSearchCompleter

    override init() {
        completer = MKLocalSearchCompleter()
        super.init()
        completer.delegate = self
        completer.resultTypes = .address
    }

    /// Turns a suggestion into a saved place with coordinates and time zone.
    func resolve(_ result: Result) async -> SavedPlace? {
        let request = MKLocalSearch.Request(completion: result.completion)
        request.resultTypes = .address
        guard let item = try? await MKLocalSearch(request: request).start().mapItems.first else { return nil }
        let coordinate = item.placemark.coordinate
        let name = result.title.components(separatedBy: ",").first?
            .trimmingCharacters(in: .whitespaces) ?? result.title
        return SavedPlace(
            name: name,
            subtitle: result.subtitle.isEmpty ? result.title : result.subtitle,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            timeZoneID: item.timeZone?.identifier)
    }

    // MARK: MKLocalSearchCompleterDelegate

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let completions = completer.results
        Task { @MainActor in
            self.results = completions.prefix(12).map {
                Result(title: $0.title, subtitle: $0.subtitle, completion: $0)
            }
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in self.results = [] }
    }
}
