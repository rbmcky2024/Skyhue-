import SwiftUI
import WeatherKit

/// The broad "look" of the sky, derived from WeatherKit's SF Symbol name so it
/// stays stable across new WeatherCondition cases.
enum SkyTheme {
    case clear, partlyCloudy, cloudy, rain, storm, snow, fog

    init(symbolName: String) {
        let s = symbolName
        if s.contains("bolt") || s.contains("tornado") || s.contains("hurricane") || s.contains("tropicalstorm") {
            self = .storm
        } else if s.contains("snow") || s.contains("sleet") || s.contains("hail") {
            self = .snow
        } else if s.contains("rain") || s.contains("drizzle") {
            self = .rain
        } else if s.contains("fog") || s.contains("haze") || s.contains("smoke") || s.contains("dust") {
            self = .fog
        } else if s.contains("cloud.sun") || s.contains("cloud.moon") || s.hasPrefix("wind") {
            self = .partlyCloudy
        } else if s.contains("cloud") {
            self = .cloudy
        } else {
            self = .clear
        }
    }

    func colors(daylight: Bool) -> [Color] {
        switch (self, daylight) {
        case (.clear, true): [Color(hex: 0x2D7DD8), Color(hex: 0x5FB4F2), Color(hex: 0x9AD3F8)]
        case (.clear, false): [Color(hex: 0x070E26), Color(hex: 0x16224A), Color(hex: 0x2B3A6B)]
        case (.partlyCloudy, true): [Color(hex: 0x3E7CC0), Color(hex: 0x76A9D8), Color(hex: 0xA9C8E4)]
        case (.partlyCloudy, false): [Color(hex: 0x0E1630), Color(hex: 0x222E52), Color(hex: 0x3A4669)]
        case (.cloudy, true): [Color(hex: 0x4F6377), Color(hex: 0x7D8FA2), Color(hex: 0xA6B3C1)]
        case (.cloudy, false): [Color(hex: 0x151B25), Color(hex: 0x262F3D), Color(hex: 0x3B4554)]
        case (.rain, true): [Color(hex: 0x33475A), Color(hex: 0x566B7F), Color(hex: 0x7B8D9E)]
        case (.rain, false): [Color(hex: 0x0D131C), Color(hex: 0x1C2633), Color(hex: 0x2E3A49)]
        case (.storm, true): [Color(hex: 0x1F2433), Color(hex: 0x3A4157), Color(hex: 0x5A6178)]
        case (.storm, false): [Color(hex: 0x07090F), Color(hex: 0x151926), Color(hex: 0x282D3E)]
        case (.snow, true): [Color(hex: 0x6E8BAA), Color(hex: 0x9DB3CA), Color(hex: 0xCAD7E4)]
        case (.snow, false): [Color(hex: 0x1D2840), Color(hex: 0x34425E), Color(hex: 0x52607B)]
        case (.fog, true): [Color(hex: 0x737C84), Color(hex: 0x9AA2A8), Color(hex: 0xBDC3C7)]
        case (.fog, false): [Color(hex: 0x1F2329), Color(hex: 0x353A41), Color(hex: 0x4B5158)]
        }
    }

    var cloudCount: Int {
        switch self {
        case .clear: 0
        case .partlyCloudy: 3
        case .fog: 4
        case .cloudy, .snow: 5
        case .rain, .storm: 6
        }
    }
}

extension SkyTheme {
    /// How much of the sky is cloud: 0 is clear, 1 is solid overcast.
    var cloudCoverage: Double {
        switch self {
        case .clear: 0.18        // a few thin wisps
        case .partlyCloudy: 0.42
        case .cloudy: 0.78
        case .rain: 0.88
        case .storm: 0.95
        case .snow: 0.80
        case .fog: 0.90
        }
    }

    /// Which cloud picture (in the asset catalog) suits this weather.
    var cloudTexture: String {
        switch self {
        case .clear: "CloudWisps"
        case .partlyCloudy: "CloudScattered"
        case .cloudy, .snow, .fog, .rain: "CloudOvercast"
        case .storm: "CloudStorm"
        }
    }

    /// 0 for bright fair-weather cloud, 1 for heavy, dark storm cloud.
    var cloudDarkness: Double {
        switch self {
        case .clear, .partlyCloudy, .fog: 0
        case .cloudy, .snow: 0.25
        case .rain: 0.7
        case .storm: 1
        }
    }
}

/// Real sky photos behind the forecast (photos from Pixabay), drifting very slowly.
///
/// Each kind of weather has its own photo, and a starry photo takes over at night; the two cross-fade
/// as the sun sets. The picture is drawn larger than the screen and eased around, a slow pan and zoom,
/// which is what gives a still photo the feel of moving clouds.
struct SkyPhoto {
    /// Daytime photo (in the asset catalog) for this weather, and how dark to make it.
    let day: String
    let dim: Double

    static func forTheme(_ theme: SkyTheme) -> SkyPhoto {
        switch theme {
        case .clear: SkyPhoto(day: "SkyClear", dim: 0.0)
        case .partlyCloudy: SkyPhoto(day: "SkyScattered", dim: 0.0)
        case .cloudy: SkyPhoto(day: "SkyOvercast", dim: 0.05)
        case .fog: SkyPhoto(day: "SkyOvercast", dim: 0.0)
        case .snow: SkyPhoto(day: "SkyOvercast", dim: 0.0)
        case .rain: SkyPhoto(day: "SkyRain", dim: 0.12)
        case .storm: SkyPhoto(day: "SkyStorm", dim: 0.2)
        }
    }
}

private struct PhotoSkyLayer: View {
    let photo: SkyPhoto
    /// 1 in full daylight, 0 at night.
    let day: Double
    /// Reduce Motion: show one still frame.
    let paused: Bool

    @State private var start = Date()

    /// A photo that fills exactly the frame it's given and is clipped to it. Without this, photos of
    /// different shapes spill by different amounts and the stack shifts off-center, leaving a dark band.
    private func filled(_ name: String) -> some View {
        Color.clear.overlay { Image(name).resizable().scaledToFill() }.clipped()
    }

    var body: some View {
        // 30 frames a second is plenty for a slow drift and halves the work of 60.
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: paused)) { timeline in
            let t = paused ? 0 : timeline.date.timeIntervalSince(start)
            // A slow figure-eight pan (about 3 minutes a loop) and a gentle breathing zoom.
            let panX = sin(t / 28) * 26
            let panY = sin(t / 41 + 1.3) * 14
            let zoom = 1.22 + sin(t / 53) * 0.03

            // The photos are drawn larger than the screen to leave room to pan. Putting them in an overlay
            // on a clear view of the screen's own size stops them from stretching the whole page.
            Color.clear.overlay {
            ZStack {
                // At night the starry photo shows through, the day photo dimmed and cooled on top of it
                // while it's still twilight; weather skies are darkened rather than swapped, so a rainy
                // night is still a rainy night.
                filled("SkyNight")
                    .opacity(day < 0.999 ? 1 : 0)

                filled(photo.day)
                    .saturation(0.55 + 0.45 * day)
                    .brightness(-(1 - day) * 0.55 - photo.dim)
                    .colorMultiply(Color(red: 0.55 + 0.45 * day, green: 0.62 + 0.38 * day, blue: 0.85 + 0.15 * day))
                    .opacity(photo.day == "SkyClear" || photo.day == "SkyScattered" ? day : 0.35 + 0.65 * day)
            }
            .scaleEffect(zoom)
            .offset(x: panX, y: panY)
            }
        }
        .allowsHitTesting(false)
        .clipped()
    }
}

/// Real clouds, cut from photos, sliding slowly across the sky in two layers at different sizes and
/// speeds (the far one bigger and slower), which is what gives the sky its sense of depth.
/// The pictures are made seamless left to right, so they scroll forever with no jump.
private struct CloudDriftLayer: View {
    let theme: SkyTheme
    /// 1 in full daylight, 0 at night.
    let day: Double
    /// Reduce Motion: show one still frame.
    let paused: Bool

    @State private var start = Date()

    /// Scales every layer's speed together.
    private static let speedUp: CGFloat = 1.7

    private struct Layer {
        let name: String
        /// Picture height as a multiple of the screen's.
        let scale: CGFloat
        /// Points a second.
        let speed: CGFloat
        let opacity: Double
        /// 0 shows the top of the picture, 1 the bottom.
        let anchor: CGFloat
        /// Clouds cut out of a blue sky (fade away at night) rather than a full overcast photo.
        let cutout: Bool
    }

    private var layers: [Layer] {
        switch theme {
        case .clear:
            [Layer(name: "CloudScattered", scale: 1.2, speed: 5, opacity: 0.3, anchor: 0.6, cutout: true)]
        case .partlyCloudy:
            [Layer(name: "CloudScattered", scale: 1.3, speed: 5, opacity: 0.95, anchor: 0.5, cutout: true),
             Layer(name: "CloudScattered", scale: 1.9, speed: 11, opacity: 0.6, anchor: 0.15, cutout: true)]
        case .cloudy, .fog, .snow:
            [Layer(name: "CloudOvercast", scale: 1.3, speed: 5, opacity: 0.55, anchor: 0.3, cutout: false),
             Layer(name: "CloudOvercast", scale: 1.9, speed: 11, opacity: 0.3, anchor: 0.7, cutout: false)]
        case .rain:
            [Layer(name: "CloudRain", scale: 1.3, speed: 6, opacity: 0.55, anchor: 0.3, cutout: false),
             Layer(name: "CloudRain", scale: 1.9, speed: 13, opacity: 0.3, anchor: 0.7, cutout: false)]
        case .storm:
            [Layer(name: "CloudStorm", scale: 1.3, speed: 7, opacity: 0.6, anchor: 0.3, cutout: false),
             Layer(name: "CloudStorm", scale: 1.9, speed: 15, opacity: 0.35, anchor: 0.7, cutout: false)]
        }
    }

    /// White by day, blue-gray at night.
    private var tint: Color {
        Color(red: 0.36 + 0.64 * day, green: 0.42 + 0.58 * day, blue: 0.56 + 0.44 * day)
    }

    var body: some View {
        // 30 frames a second is plenty for a slow drift.
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: paused)) { timeline in
            let t = paused ? 0 : timeline.date.timeIntervalSince(start)
            Canvas { context, size in
                for (index, layer) in layers.enumerated() {
                    let image = context.resolve(Image(layer.name))
                    let height = size.height * layer.scale
                    let width = height * image.size.width / max(image.size.height, 1)
                    let y = -(height - size.height) * layer.anchor + CGFloat(sin(t / 37 + Double(index))) * 6

                    var drawing = context
                    drawing.opacity = layer.opacity * (layer.cutout ? 0.3 + 0.7 * day : 0.6 + 0.4 * day)
                    drawing.addFilter(.colorMultiply(tint))
                    let offset = -((CGFloat(t) * layer.speed * Self.speedUp + width * CGFloat(index) * 0.37)
                        .truncatingRemainder(dividingBy: width))
                    // Draw the repeats into one layer first and fade that layer once. Fading each repeat
                    // separately would double the opacity where they overlap, a thin bright line.
                    drawing.drawLayer { layerContext in
                        var x = offset
                        while x < size.width {
                            // A point of overlap hides hairline gaps between repeats.
                            layerContext.draw(image, in: CGRect(x: x, y: y, width: width + 1, height: height))
                            x += width
                        }
                    }
                }
            }
            // Keep the lower part calmer so the forecast cards stay readable.
            .mask(LinearGradient(colors: [.black, .black, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom))
        }
        .allowsHitTesting(false)
    }
}

/// Today's sunrise and sunset, which let the sky follow the real sun: it fades between night and
/// day colors around those times, warms up at golden hour, and the sun glow arcs across the sky.
struct SunTimes: Equatable {
    let sunrise: Date
    let sunset: Date

    /// nil where the sun doesn't rise or set (polar day/night); the sky then just uses `isDaylight`.
    init?(_ day: DayWeather?) {
        guard let sunrise = day?.sun.sunrise, let sunset = day?.sun.sunset, sunset > sunrise else { return nil }
        self.sunrise = sunrise
        self.sunset = sunset
    }
}

/// Where the sky is in the day at one moment.
private struct SkyState {
    /// 0 = full night colors, 1 = full day colors.
    var dayFactor: Double
    /// 0...1 strength of the sunrise/sunset warm glow.
    var glow: Double
    var isEvening: Bool
    /// 0 at sunrise → 1 at sunset; nil at night or without sun times.
    var sunProgress: Double?
}

/// Animated, condition-aware sky: gradient, sun glow, stars, drifting clouds, rain, snow, lightning.
struct SkyBackground: View {
    let theme: SkyTheme
    let isDaylight: Bool
    var sun: SunTimes? = nil
    /// Show the sky as it will be at this moment instead of now (used while scrubbing through the day).
    var time: Date? = nil
    /// Only the page on screen should thump on lightning; the city-list cards and neighbouring pages shouldn't.
    var playsHaptics = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Optional so previews (which have no settings in the environment) still work.
    @Environment(AppSettings.self) private var settings: AppSettings?

    var body: some View {
        ZStack {
            // The sky colors only need refreshing every so often: sunrise and sunset take an hour.
            TimelineView(.periodic(from: .now, by: 30)) { timeline in
                let state = skyState(at: time ?? timeline.date)
                ZStack {
                    LinearGradient(colors: theme.colors(daylight: false), startPoint: .top, endPoint: .bottom)
                    LinearGradient(colors: theme.colors(daylight: true), startPoint: .top, endPoint: .bottom)
                        .opacity(state.dayFactor)
                    if state.glow > 0.01 { glowOverlay(state) }
                    // A real sky photo, drifting slowly (see PhotoSkyLayer).
                    PhotoSkyLayer(photo: SkyPhoto.forTheme(theme), day: state.dayFactor, paused: reduceMotion)
                    // ...and real clouds drifting across it.
                    CloudDriftLayer(theme: theme, day: state.dayFactor, paused: reduceMotion)
                    // A little shade keeps the white text readable on pale skies.
                    Color.black.opacity(0.14)
                }
                .skyPalette(settings?.skyPalette ?? .classic)
            }

            TimelineView(.animation(paused: reduceMotion)) { timeline in
                let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                let state = skyState(at: time ?? (reduceMotion ? Date() : timeline.date))
                Canvas { context, size in
                    draw(in: &context, size: size, time: t, state: state)
                }
            }
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.8), value: isDaylight)
        .animation(.easeInOut(duration: 0.35), value: theme)
        .task(id: "\(playsHaptics)-\(theme == .storm)-\(settings?.weatherHaptics ?? true)") {
            await thunderHaptics()
        }
    }

    /// A thump at each lightning strike, then a softer one as the thunder rolls in. Strikes are
    /// every 7.3 s on the same clock the lightning is drawn with, so they land together.
    private func thunderHaptics() async {
        guard playsHaptics, theme == .storm, !reduceMotion, settings?.weatherHaptics ?? true else { return }
        let period = 7.3
        while !Task.isCancelled {
            let phase = Date().timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period)
            try? await Task.sleep(for: .seconds(period - phase))
            if Task.isCancelled { break }
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            try? await Task.sleep(for: .milliseconds(650))
            if Task.isCancelled { break }
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.7)
        }
    }

    // MARK: Time of day

    private func skyState(at now: Date) -> SkyState {
        guard let sun else {
            return SkyState(dayFactor: isDaylight ? 1 : 0, glow: 0, isEvening: false, sunProgress: nil)
        }

        func smooth(_ x: Double) -> Double {
            let c = min(max(x, 0), 1)
            return c * c * (3 - 2 * c)
        }

        // We only know today's sunrise and sunset. For other days (scrubbing ahead) reuse them, moved
        // by whole days to the day `now` falls in. Each day is taken as running from the middle of
        // one night to the middle of the next, centred on solar noon. Sun times drift by about a
        // minute a day, which doesn't matter for a sky.
        let day: TimeInterval = 86_400
        let solarNoon = sun.sunrise.addingTimeInterval(sun.sunset.timeIntervalSince(sun.sunrise) / 2)
        let shift = (now.timeIntervalSince(solarNoon) / day).rounded() * day
        let sunrise = sun.sunrise.addingTimeInterval(shift)
        let sunset = sun.sunset.addingTimeInterval(shift)

        // Fade night ↔ day over the hour around sunrise and sunset.
        let ramp: TimeInterval = 30 * 60
        let up = smooth((now.timeIntervalSince(sunrise) + ramp) / (2 * ramp))
        let down = smooth((sunset.timeIntervalSince(now) + ramp) / (2 * ramp))

        // Warm glow peaks at sunrise/sunset and fades out 50 minutes either side.
        let window: TimeInterval = 50 * 60
        let morning = max(0, 1 - abs(now.timeIntervalSince(sunrise)) / window)
        let evening = max(0, 1 - abs(now.timeIntervalSince(sunset)) / window)

        var progress: Double?
        if now >= sunrise && now <= sunset {
            progress = now.timeIntervalSince(sunrise) / sunset.timeIntervalSince(sunrise)
        }
        return SkyState(dayFactor: min(up, down), glow: max(morning, evening),
                        isEvening: evening > morning, sunProgress: progress)
    }

    /// Peach/pink at dawn, orange/magenta at dusk, with a deeper sky above. Overcast skies get a muted version.
    private func glowOverlay(_ state: SkyState) -> some View {
        let overcast = theme != .clear && theme != .partlyCloudy
        let a = state.glow * (overcast ? 0.35 : 1)
        let top = state.isEvening ? Color(hex: 0x3B2A6B) : Color(hex: 0x5A5C9E)
        let middle = state.isEvening ? Color(hex: 0xD94A8C) : Color(hex: 0xFF8FA3)
        let low = state.isEvening ? Color(hex: 0xFF7A45) : Color(hex: 0xFFB38A)
        return LinearGradient(
            stops: [
                .init(color: top.opacity(0.5 * a), location: 0),
                .init(color: middle.opacity(0.3 * a), location: 0.35),
                .init(color: low.opacity(0.85 * a), location: 0.6),
                .init(color: low.opacity(0.6 * a), location: 1),
            ],
            startPoint: .top, endPoint: .bottom)
    }

    /// Straight-line blend between two hex colors.
    private func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> Color {
        func channel(_ shift: UInt32) -> Double {
            let x = Double((a >> shift) & 0xFF), y = Double((b >> shift) & 0xFF)
            return (x + (y - x) * t) / 255
        }
        return Color(red: channel(16), green: channel(8), blue: channel(0))
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, time t: Double, state: SkyState) {
        let w = size.width, h = size.height

        // Sun glow (day, clear-ish) or stars (night, clear-ish); both fade through twilight.
        if theme == .clear || theme == .partlyCloudy {
            if state.dayFactor > 0.01 {
                // With real sun times the glow rides an arc: low in the east at sunrise, high at
                // midday, low in the west at sunset. Otherwise it sits in the top corner.
                let progress = state.sunProgress
                let low = progress.map { 1 - sin(.pi * $0) } ?? 0
                let center = CGPoint(x: progress.map { w * (0.12 + 0.76 * $0) } ?? w * 0.82,
                                     y: h * (0.06 + 0.42 * low))
                let pulse = 1 + 0.04 * sin(t * 0.6)
                let r = w * 0.75 * pulse
                // Warmer and redder as the sun nears the horizon.
                let core = mix(0xFFE7A8, 0xFF9A4D, low)
                let halo = mix(0xFFD27A, 0xFF6A3A, low)
                context.fill(
                    Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                    with: .radialGradient(
                        Gradient(colors: [core.opacity(0.55 * state.dayFactor), halo.opacity(0.18 * state.dayFactor), .clear]),
                        center: center, startRadius: 0, endRadius: r))
            }
            if state.dayFactor < 0.99 {
                let night = 1 - state.dayFactor
                for i in 0..<70 {
                    let x = rand(i, 1) * w
                    let y = rand(i, 2) * h * 0.6
                    let twinkle = 0.45 + 0.55 * (0.5 + 0.5 * sin(t * (0.6 + rand(i, 3) * 1.6) + rand(i, 4) * 6))
                    let s = 0.8 + rand(i, 5) * 1.6
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: s, height: s)),
                                 with: .color(.white.opacity(0.85 * twinkle * night)))
                }
            }
        }

        // Rain streaks
        if theme == .rain || theme == .storm {
            let count = theme == .storm ? 140 : 100
            var streaks = Path()
            for i in 0..<count {
                let speed = 0.9 + rand(i, 13) * 0.6                   // screens per second
                let x = rand(i, 14) * (w + 60) - 30
                let y = ((rand(i, 15) + t * speed).truncatingRemainder(dividingBy: 1)) * (h + 60) - 30
                let len = 14 + rand(i, 16) * 14
                streaks.move(to: CGPoint(x: x, y: y))
                streaks.addLine(to: CGPoint(x: x - len * 0.15, y: y + len))
            }
            context.stroke(streaks, with: .color(.white.opacity(0.28)), lineWidth: 1.1)
        }

        // Snowflakes
        if theme == .snow {
            for i in 0..<90 {
                let speed = 0.05 + rand(i, 17) * 0.07
                let sway = sin(t * (0.5 + rand(i, 18)) + rand(i, 19) * 6) * 14
                let x = rand(i, 20) * w + sway
                let y = ((rand(i, 21) + t * speed).truncatingRemainder(dividingBy: 1)) * (h + 20) - 10
                let s = 2 + rand(i, 22) * 4
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: s, height: s)),
                             with: .color(.white.opacity(0.75)))
            }
        }

        // Lightning every ~7 seconds: a jagged bolt with a glow, a double flash, and a quick fade.
        // Skipped under Reduce Motion (time is frozen there, which would leave a flash stuck on).
        if theme == .storm && !reduceMotion {
            let period = 7.3
            let strike = Int(t / period)
            let phase = t.truncatingRemainder(dividingBy: period)

            let flash: Double = phase < 0.08 ? 0.35 : (phase > 0.18 && phase < 0.24 ? 0.2 : 0)
            if flash > 0 {
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white.opacity(flash)))
            }

            // Bolt brightness: strong first strike, dim flicker, brighter return stroke, then fade out.
            let boltAlpha: Double
            switch phase {
            case ..<0.08: boltAlpha = 1
            case ..<0.18: boltAlpha = 0.25
            case ..<0.26: boltAlpha = 0.85
            case ..<0.45: boltAlpha = 0.85 * (1 - (phase - 0.26) / 0.19)
            default: boltAlpha = 0
            }
            if boltAlpha > 0 {
                let bolt = boltPaths(strike: strike, size: size)
                var glow = context
                glow.addFilter(.blur(radius: 9))
                glow.stroke(bolt, with: .color(Color(hex: 0xCFE0FF).opacity(0.7 * boltAlpha)), lineWidth: 9)
                context.stroke(bolt, with: .color(.white.opacity(boltAlpha)),
                               style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            }
        }
    }

    /// A jagged bolt from the top of the screen with one side branch. The shape depends only on
    /// the strike number, so each strike looks different but stays steady while it fades.
    private func boltPaths(strike: Int, size: CGSize) -> Path {
        let w = size.width, h = size.height
        let seed = strike &* 31 &+ 7
        var path = Path()

        var x = w * (0.15 + rand(seed, 30) * 0.7)
        let endY = h * (0.42 + rand(seed, 31) * 0.18)
        let segments = 9
        path.move(to: CGPoint(x: x, y: 0))

        var branchOrigin = CGPoint(x: x, y: 0)
        for s in 1...segments {
            x += (rand(seed &* 13 &+ s, 32) - 0.5) * w * 0.17
            let point = CGPoint(x: x, y: endY * CGFloat(s) / CGFloat(segments))
            path.addLine(to: point)
            if s == 4 { branchOrigin = point }
        }

        // Side branch that peels off partway down and heads outward.
        let direction: CGFloat = rand(seed, 33) > 0.5 ? 1 : -1
        var bx = branchOrigin.x, by = branchOrigin.y
        path.move(to: branchOrigin)
        for s in 1...4 {
            bx += direction * (0.04 + rand(seed &* 17 &+ s, 34) * 0.05) * w
            by += (endY / CGFloat(segments)) * (0.7 + rand(seed &* 19 &+ s, 35) * 0.5)
            path.addLine(to: CGPoint(x: bx, y: by))
        }
        return path
    }

    /// Cheap deterministic pseudo-random number in 0..<1 for particle `i`, channel `k`.
    private func rand(_ i: Int, _ k: Int) -> Double {
        let v = sin(Double(i) * 12.9898 + Double(k) * 78.233) * 43758.5453
        return v - floor(v)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self = Color(.sRGB,
                     red: Double((hex >> 16) & 0xFF) / 255,
                     green: Double((hex >> 8) & 0xFF) / 255,
                     blue: Double(hex & 0xFF) / 255,
                     opacity: opacity)
    }
}

#Preview {
    SkyBackground(theme: .rain, isDaylight: true)
}

#Preview("Partly cloudy") {
    SkyBackground(theme: .partlyCloudy, isDaylight: true)
}
