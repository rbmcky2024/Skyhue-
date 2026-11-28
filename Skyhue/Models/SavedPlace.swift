import Foundation
import CoreLocation

/// A city the user has saved to their list.
struct SavedPlace: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var subtitle: String
    var latitude: Double
    var longitude: Double
    var timeZoneID: String?

    var location: CLLocation { CLLocation(latitude: latitude, longitude: longitude) }
    var timeZone: TimeZone { timeZoneID.flatMap(TimeZone.init(identifier:)) ?? .current }
}

/// One swipeable page in the main screen: either "My Location" or a saved city.
struct WeatherPage: Identifiable, Hashable {
    static let currentID = "current"

    let id: String
    let title: String
    let location: CLLocation?
    let timeZone: TimeZone
    let isCurrentLocation: Bool

    static func == (lhs: WeatherPage, rhs: WeatherPage) -> Bool {
        lhs.id == rhs.id && lhs.title == rhs.title
            && lhs.location?.coordinate.latitude == rhs.location?.coordinate.latitude
            && lhs.location?.coordinate.longitude == rhs.location?.coordinate.longitude
    }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
