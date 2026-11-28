import SwiftUI
import Observation

enum UnitChoice: String, CaseIterable, Identifiable {
    case system, fahrenheit, celsius
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: "Automatic"
        case .fahrenheit: "Fahrenheit (°F)"
        case .celsius: "Celsius (°C)"
        }
    }
}

/// Color scheme for the sky backgrounds. Each one re-tints the condition-based gradient
/// (rain stays gray-ish, clear stays bright), so the weather still reads at a glance.
enum SkyPalette: String, CaseIterable, Identifiable {
    case classic, vivid, violet, forest, ember, rose, graphite, midnight
    var id: String { rawValue }

    var label: String {
        switch self {
        case .classic: "Classic"
        case .vivid: "Vivid"
        case .violet: "Violet"
        case .forest: "Forest"
        case .ember: "Ember"
        case .rose: "Rose"
        case .graphite: "Graphite"
        case .midnight: "Midnight"
        }
    }

    var saturation: Double {
        switch self {
        case .classic: 1
        case .vivid: 1.4
        case .violet, .forest: 1.05
        case .ember, .rose: 1.15
        case .graphite: 0
        case .midnight: 0.9
        }
    }

    /// Degrees of hue rotation applied to the default blue sky.
    var hue: Double {
        switch self {
        case .classic, .vivid, .graphite, .midnight: 0
        case .violet: 60
        case .forest: -90
        case .ember: 150
        case .rose: 105 // blue → pink
        }
    }

    var brightness: Double {
        switch self {
        case .vivid: 0.03
        case .midnight: -0.22
        default: 0
        }
    }
}

extension View {
    /// Re-tints a gradient (or any view) with a sky palette.
    func skyPalette(_ palette: SkyPalette) -> some View {
        self.saturation(palette.saturation)
            .hueRotation(.degrees(palette.hue))
            .brightness(palette.brightness)
    }
}

/// How the forecast cards look over the sky.
enum CardStyle: String, CaseIterable, Identifiable {
    /// Colored with the sky: each card picks up the current weather's tint.
    case tinted
    /// Plain frosted glass.
    case glass

    var id: String { rawValue }
    var label: String {
        switch self {
        case .tinted: "Tinted"
        case .glass: "Glass"
        }
    }
}

enum PrecipitationUnit: String, CaseIterable, Identifiable {
    case system, inches, millimeters
    var id: String { rawValue }

    /// Label for pickers; `system` shows what it currently resolves to.
    var label: String {
        switch self {
        case .system: "Use system setting (\(Locale.current.measurementSystem == .us ? "in" : "mm"))"
        case .inches: "Inches (in)"
        case .millimeters: "Millimeters (mm)"
        }
    }
}

/// User preferences plus the formatting helpers that depend on them.
@Observable
final class AppSettings {
    var unitChoice: UnitChoice {
        didSet {
            UserDefaults.standard.set(unitChoice.rawValue, forKey: "unitChoice")
            WidgetSync.publish()
        }
    }

    var notifySevereAlerts: Bool {
        didSet { UserDefaults.standard.set(notifySevereAlerts, forKey: NotificationService.severeKey) }
    }

    var notifyRainSoon: Bool {
        didSet { UserDefaults.standard.set(notifyRainSoon, forKey: NotificationService.rainKey) }
    }

    var precipitationUnit: PrecipitationUnit {
        didSet { UserDefaults.standard.set(precipitationUnit.rawValue, forKey: "precipitationUnit") }
    }

    var skyPalette: SkyPalette {
        didSet {
            UserDefaults.standard.set(skyPalette.rawValue, forKey: "skyPalette")
            WidgetSync.publish() // widgets and the watch use the same color scheme
        }
    }

    var cardStyle: CardStyle {
        didSet { UserDefaults.standard.set(cardStyle.rawValue, forKey: "cardStyle") }
    }

    /// Raindrops on the cards in rain, frost in snow, and the glow on very hot days.
    var weatherEffects: Bool {
        didSet { UserDefaults.standard.set(weatherEffects, forKey: "weatherEffects") }
    }

    /// A thump when lightning strikes in a storm.
    var weatherHaptics: Bool {
        didSet { UserDefaults.standard.set(weatherHaptics, forKey: "weatherHaptics") }
    }

    init() {
        unitChoice = UnitChoice(rawValue: UserDefaults.standard.string(forKey: "unitChoice") ?? "") ?? .system
        precipitationUnit = PrecipitationUnit(
            rawValue: UserDefaults.standard.string(forKey: "precipitationUnit") ?? "") ?? .system
        skyPalette = SkyPalette(rawValue: UserDefaults.standard.string(forKey: "skyPalette") ?? "") ?? .classic
        cardStyle = CardStyle(rawValue: UserDefaults.standard.string(forKey: "cardStyle") ?? "") ?? .tinted
        // These are on unless the user turned them off (a missing key means "never touched", not off).
        weatherEffects = UserDefaults.standard.object(forKey: "weatherEffects") as? Bool ?? true
        weatherHaptics = UserDefaults.standard.object(forKey: "weatherHaptics") as? Bool ?? true
        notifySevereAlerts = UserDefaults.standard.bool(forKey: NotificationService.severeKey)
        notifyRainSoon = UserDefaults.standard.bool(forKey: NotificationService.rainKey)
    }

    var usesImperial: Bool {
        switch unitChoice {
        case .system: Locale.current.measurementSystem == .us
        case .fahrenheit: true
        case .celsius: false
        }
    }

    // MARK: Formatting

    func degrees(_ m: Measurement<UnitTemperature>) -> Double {
        m.converted(to: usesImperial ? .fahrenheit : .celsius).value
    }

    func temp(_ m: Measurement<UnitTemperature>) -> String {
        "\(Int(degrees(m).rounded()))°"
    }

    func speed(_ m: Measurement<UnitSpeed>) -> (value: String, unit: String) {
        let unit: UnitSpeed = usesImperial ? .milesPerHour : .kilometersPerHour
        return ("\(Int(m.converted(to: unit).value.rounded()))", usesImperial ? "mph" : "km/h")
    }

    func distance(_ m: Measurement<UnitLength>) -> String {
        let unit: UnitLength = usesImperial ? .miles : .kilometers
        let v = m.converted(to: unit).value
        let text = v >= 10 ? "\(Int(v.rounded()))" : String(format: "%.1f", v)
        return "\(text) \(usesImperial ? "mi" : "km")"
    }

    var usesInchesForPrecipitation: Bool {
        switch precipitationUnit {
        case .system: Locale.current.measurementSystem == .us
        case .inches: true
        case .millimeters: false
        }
    }

    /// Rain/snow depth, e.g. `.55"` or `14 mm`.
    func precipitation(_ m: Measurement<UnitLength>) -> String {
        if usesInchesForPrecipitation {
            let inches = m.converted(to: .inches).value
            if inches > 0 && inches < 0.01 { return "<.01\"" }
            var text = String(format: "%.2f", inches)
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
            if text.hasPrefix("0.") { text.removeFirst() } // Apple style: .55"
            return "\(text.isEmpty ? "0" : text)\""
        }
        let mm = m.converted(to: .millimeters).value
        let text = mm >= 10 ? "\(Int(mm.rounded()))" : String(format: "%.1f", mm)
        return "\(text.hasSuffix(".0") ? String(text.dropLast(2)) : text) mm"
    }

    func pressure(_ m: Measurement<UnitPressure>) -> (value: String, unit: String) {
        if usesImperial {
            return (String(format: "%.2f", m.converted(to: .inchesOfMercury).value), "inHg")
        }
        return ("\(Int(m.converted(to: .hectopascals).value.rounded()))", "hPa")
    }
}
