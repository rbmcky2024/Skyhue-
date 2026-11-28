import SwiftUI

// MARK: - Environment

extension EnvironmentValues {
    /// The look of the sky behind the cards, so cards can pick up its tint and weather.
    @Entry var skyTheme: SkyTheme = .partlyCloudy
    @Entry var skyIsDaylight = true
    /// Today's sunrise/sunset for the sky behind a sheet, so it shows the same twilight as the page.
    @Entry var skySun: SunTimes? = nil
    /// The id of the page currently on screen. Pages next to it are alive too (the pager preloads
    /// them), so anything with side effects, like haptics, checks this.
    @Entry var activePageID: String?
}

// MARK: - Card background

/// The surface behind every forecast card.
///
/// Two looks that are different on any sky:
/// - **Tinted:** solid, rounded, borderless panels in a vivid color for the weather (deep blue for
///   rain, bright blue for a clear day, violet for storms). You can't see the sky through them.
/// - **Glass:** tighter, see-through frosted glass with a bright rim; the sky shows blurred behind it.
///
/// In rain, cards get beaded with droplets, and in snow they frost over.
struct CardBackground: View {
    @Environment(AppSettings.self) private var settings: AppSettings?
    @Environment(\.skyTheme) private var theme
    @Environment(\.skyIsDaylight) private var isDaylight

    private var tint: Color { theme.cardTint(daylight: isDaylight) }

    var body: some View {
        let style = settings?.cardStyle ?? .tinted
        let palette = settings?.skyPalette ?? .classic
        // Different shape as well as different fill, so the switch is obvious at a glance.
        let shape = RoundedRectangle(cornerRadius: style == .tinted ? 28 : 16, style: .continuous)

        ZStack {
            switch style {
            case .glass:
                shape.fill(.ultraThinMaterial)
                shape.fill(.white.opacity(0.07))
            case .tinted:
                shape.fill(tint)
                    .opacity(0.94)
                    .skyPalette(palette)
                // Light from above, catching the top edge, and a touch of shade at the bottom.
                shape.fill(LinearGradient(colors: [.white.opacity(0.22), .clear, .black.opacity(0.14)],
                                          startPoint: .top, endPoint: .bottom))
            }

            if settings?.weatherEffects ?? true {
                switch theme {
                case .rain, .storm: RainBeads().clipShape(shape)
                case .snow: Frost().clipShape(shape)
                default: EmptyView()
                }
            }

            // Glass gets a bright rim; Tinted panels have no outline, just the soft light on top.
            if style == .glass {
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.12)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 1.2)
            }
        }
    }
}

extension SkyTheme {
    /// The panel color for Tinted cards, chosen by weather rather than taken from the (often gray)
    /// sky, so the cards stand out from it.
    func cardTint(daylight: Bool) -> Color {
        switch (self, daylight) {
        case (.clear, true): Color(hex: 0x1E7FE0)
        case (.clear, false): Color(hex: 0x2B2F9A)
        case (.partlyCloudy, true): Color(hex: 0x2F78D0)
        case (.partlyCloudy, false): Color(hex: 0x2A3A8A)
        case (.cloudy, true): Color(hex: 0x4A78A8)
        case (.cloudy, false): Color(hex: 0x2B4268)
        case (.rain, true): Color(hex: 0x2556A8)
        case (.rain, false): Color(hex: 0x1F3F94)
        case (.storm, true): Color(hex: 0x4A3A98)
        case (.storm, false): Color(hex: 0x37288A)
        case (.snow, true): Color(hex: 0x4F9CCB)
        case (.snow, false): Color(hex: 0x30609A)
        case (.fog, true): Color(hex: 0x5E8A86)
        case (.fog, false): Color(hex: 0x38605C)
        }
    }
}

/// The fill behind rows in Settings and the city list: the same Tinted or Glass look as the cards,
/// as a plain rectangle (the list clips it to the rounded section).
struct SectionRowBackground: View {
    @Environment(AppSettings.self) private var settings: AppSettings?
    @Environment(\.skyTheme) private var theme
    @Environment(\.skyIsDaylight) private var isDaylight

    var body: some View {
        let style = settings?.cardStyle ?? .tinted
        let palette = settings?.skyPalette ?? .classic
        ZStack {
            switch style {
            case .glass:
                Rectangle().fill(.ultraThinMaterial)
                Rectangle().fill(.white.opacity(0.07))
            case .tinted:
                // Flat color: a highlight here would repeat on every row and stripe the section.
                Rectangle().fill(theme.cardTint(daylight: isDaylight)).opacity(0.94).skyPalette(palette)
            }
        }
    }
}

/// Puts the sky behind a sheet and hands the same sky to everything inside it, so the sheet's
/// cards and rows pick up its tint.
struct SkySheetModifier: ViewModifier {
    let theme: SkyTheme
    let isDaylight: Bool
    let sun: SunTimes?

    func body(content: Content) -> some View {
        content
            .environment(\.skyTheme, theme)
            .environment(\.skyIsDaylight, isDaylight)
            .environment(\.skySun, sun)
            .presentationBackground {
                ZStack {
                    SkyBackground(theme: theme, isDaylight: isDaylight, sun: sun)
                    // Pale skies (cloudy, snow) would wash out the white text on sheets; a light
                    // shade keeps it readable without hiding the weather.
                    Color.black.opacity(0.2)
                }
            }
    }
}

extension View {
    func skySheet(theme: SkyTheme, isDaylight: Bool, sun: SunTimes?) -> some View {
        modifier(SkySheetModifier(theme: theme, isDaylight: isDaylight, sun: sun))
    }
}

// MARK: - Weather effects on cards

/// Droplets stuck to the glass. Most sit still; a few slowly slide down and leave a trail.
private struct RainBeads: View {
    /// Different for every card, so a column of identical rows doesn't repeat the same drops.
    @State private var seed = Int.random(in: 0..<10_000)

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                // Fewer drops on small cards, so a short row isn't covered.
                let count = min(16, max(3, Int(size.width * size.height / 6_000)))
                for i in 0..<count {
                    let x = rand(i, 1) * size.width
                    let radius = 2.2 + rand(i, 2) * 3.8
                    let slides = i % 5 == 0           // every fifth drop is running down the glass
                    var y = rand(i, 3) * size.height
                    if slides {
                        let cycle = 14 + rand(i, 4) * 10                 // seconds to run the full height
                        y = ((rand(i, 3) + t / cycle).truncatingRemainder(dividingBy: 1)) * (size.height + 20) - 10
                        // The trail it leaves behind.
                        var trail = Path()
                        trail.move(to: CGPoint(x: x, y: y - 26))
                        trail.addLine(to: CGPoint(x: x, y: y))
                        context.stroke(trail, with: .linearGradient(
                            Gradient(colors: [.clear, .white.opacity(0.16)]),
                            startPoint: CGPoint(x: x, y: y - 26), endPoint: CGPoint(x: x, y: y)),
                            lineWidth: radius * 0.5)
                    }

                    let drop = CGRect(x: x - radius, y: y - radius * 1.15, width: radius * 2, height: radius * 2.3)
                    // Clear in the middle, brighter toward the lower edge, like a lens.
                    context.fill(Path(ellipseIn: drop), with: .radialGradient(
                        Gradient(colors: [.white.opacity(0.02), .white.opacity(0.3)]),
                        center: CGPoint(x: x, y: y - radius * 0.3), startRadius: 0, endRadius: radius * 1.3))
                    // The small bright glint on the upper left.
                    context.fill(Path(ellipseIn: CGRect(x: x - radius * 0.55, y: y - radius * 0.85,
                                                        width: radius * 0.6, height: radius * 0.5)),
                                 with: .color(.white.opacity(0.75)))
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// Cheap pseudo-random number in 0..<1 for drop `i`, channel `k` (the same for a given card).
    private func rand(_ i: Int, _ k: Int) -> Double {
        let v = sin(Double(i + seed * 17) * 12.9898 + Double(k) * 78.233) * 43758.5453
        return v - floor(v)
    }
}

/// Frost creeping in from the card's edges, with a few ice crystals.
private struct Frost: View {
    var body: some View {
        ZStack {
            // Frost thickest at the top and bottom edges.
            LinearGradient(stops: [.init(color: .white.opacity(0.28), location: 0),
                                   .init(color: .clear, location: 0.35),
                                   .init(color: .clear, location: 0.7),
                                   .init(color: .white.opacity(0.18), location: 1)],
                           startPoint: .top, endPoint: .bottom)
            Canvas { context, size in
                for i in 0..<26 {
                    let x = rand(i, 1) * size.width
                    // Crystals cluster toward the edges.
                    let edge = rand(i, 2)
                    let y = edge < 0.5 ? edge * 0.5 * size.height : size.height - (1 - edge) * 0.5 * size.height
                    let s = 1.2 + rand(i, 3) * 2.2
                    var star = Path()
                    star.move(to: CGPoint(x: x - s, y: y)); star.addLine(to: CGPoint(x: x + s, y: y))
                    star.move(to: CGPoint(x: x, y: y - s)); star.addLine(to: CGPoint(x: x, y: y + s))
                    context.stroke(star, with: .color(.white.opacity(0.55)), lineWidth: 0.7)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func rand(_ i: Int, _ k: Int) -> Double {
        let v = sin(Double(i) * 39.3467 + Double(k) * 11.135) * 24634.6345
        return v - floor(v)
    }
}
