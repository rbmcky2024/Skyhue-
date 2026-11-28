import Foundation

/// Popular cities offered when the search field is empty, so adding a location is one tap.
enum SuggestedCities {
    static let all: [SavedPlace] = [
        make("New York", "New York, United States", 40.7128, -74.0060, "America/New_York"),
        make("Los Angeles", "California, United States", 34.0522, -118.2437, "America/Los_Angeles"),
        make("Toronto", "Ontario, Canada", 43.6532, -79.3832, "America/Toronto"),
        make("Mexico City", "Mexico", 19.4326, -99.1332, "America/Mexico_City"),
        make("São Paulo", "Brazil", -23.5558, -46.6396, "America/Sao_Paulo"),
        make("London", "United Kingdom", 51.5074, -0.1278, "Europe/London"),
        make("Paris", "France", 48.8566, 2.3522, "Europe/Paris"),
        make("Rome", "Italy", 41.9028, 12.4964, "Europe/Rome"),
        make("Reykjavík", "Iceland", 64.1466, -21.9426, "Atlantic/Reykjavik"),
        make("Cape Town", "South Africa", -33.9249, 18.4241, "Africa/Johannesburg"),
        make("Dubai", "United Arab Emirates", 25.2048, 55.2708, "Asia/Dubai"),
        make("Mumbai", "India", 19.0760, 72.8777, "Asia/Kolkata"),
        make("Singapore", "Singapore", 1.3521, 103.8198, "Asia/Singapore"),
        make("Tokyo", "Japan", 35.6762, 139.6503, "Asia/Tokyo"),
        make("Sydney", "Australia", -33.8688, 151.2093, "Australia/Sydney"),
        make("Honolulu", "Hawaii, United States", 21.3099, -157.8581, "Pacific/Honolulu"),
    ]

    private static func make(_ name: String, _ subtitle: String, _ lat: Double, _ lon: Double,
                             _ zone: String) -> SavedPlace {
        SavedPlace(name: name, subtitle: subtitle, latitude: lat, longitude: lon, timeZoneID: zone)
    }
}
