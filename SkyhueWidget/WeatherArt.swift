//
//  WeatherArt.swift
//  SkyhueWidget
//
//  The weather, drawn as a still picture on the widget's sky. Widgets can't animate, so this is the
//  app's moving sky frozen into one good-looking frame.
//

import SwiftUI

struct WeatherArt: View {
    let symbol: String
    let isDaylight: Bool

    private enum Kind { case clear, partlyCloudy, cloudy, rain, storm, snow, fog }

    private var kind: Kind {
        if symbol.contains("bolt") || symbol.contains("tornado") || symbol.contains("hurricane") { return .storm }
        if symbol.contains("snow") || symbol.contains("sleet") || symbol.contains("hail") { return .snow }
        if symbol.contains("rain") || symbol.contains("drizzle") { return .rain }
        if symbol.contains("fog") || symbol.contains("haze") || symbol.contains("smoke") || symbol.contains("dust") { return .fog }
        if symbol.contains("cloud.sun") || symbol.contains("cloud.moon") { return .partlyCloudy }
        if symbol.contains("cloud") { return .cloudy }
        return .clear
    }

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            switch kind {
            // Real sky photos (from Pixabay), the same ones the app uses; at night the starry one.
            // They're shown at partial strength so the sky color underneath, with the app's color
            // scheme applied, still tints them.
            case .clear:
                photo(&context, size, isDaylight ? "SkyClear" : "SkyNight", opacity: 0.8)
            case .partlyCloudy:
                photo(&context, size, isDaylight ? "SkyScattered" : "SkyNight", opacity: 0.8)
            case .cloudy:
                photo(&context, size, "SkyOvercast", opacity: 0.72)
            case .fog:
                photo(&context, size, "SkyOvercast", opacity: 0.6)
                fog(&context, w, h)
            case .rain:
                photo(&context, size, "SkyRain", opacity: 0.8)
                rain(&context, w, h, count: 46)
            case .storm:
                photo(&context, size, "SkyStorm", opacity: 0.85)
                rain(&context, w, h, count: 60)
                bolt(&context, w, h)
            case .snow:
                photo(&context, size, "SkyOvercast", opacity: 0.6)
                snow(&context, w, h)
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: Pieces

    private func sunOrStars(_ context: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat, strength: Double) {
        if isDaylight {
            let center = CGPoint(x: w * 0.85, y: h * 0.05)
            let r = w * 0.8
            context.fill(
                Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                with: .radialGradient(
                    Gradient(colors: [Color(hex: 0xFFE7A8).opacity(0.65 * strength),
                                      Color(hex: 0xFFD27A).opacity(0.2 * strength), .clear]),
                    center: center, startRadius: 0, endRadius: r))
        } else {
            for i in 0..<42 {
                let x = rand(i, 1) * w, y = rand(i, 2) * h * 0.75
                let s = 0.9 + rand(i, 3) * 1.6
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: s, height: s)),
                             with: .color(.white.opacity((0.4 + rand(i, 4) * 0.5) * strength)))
            }
        }
    }

    /// A sky photo filling the widget, cropped to fit. At night it's dimmed so the text stands out.
    private func photo(_ context: inout GraphicsContext, _ size: CGSize, _ name: String, opacity: Double) {
        let image = context.resolve(Image(name))
        let source = image.size
        let scale = max(size.width / source.width, size.height / source.height) * 1.1
        let w = source.width * scale, h = source.height * scale

        var layer = context
        layer.opacity = opacity
        layer.draw(image, in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
        // A little shade so the white text stays readable on pale photos.
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(isDaylight ? 0.16 : 0.1)))
    }

    private func clouds(_ context: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat,
                        count: Int, opacity: Double, dark: Bool = false) {
        var layer = context
        layer.addFilter(.blur(radius: 14))
        let base: Color = dark ? Color(hex: 0xC5D0DD) : (isDaylight ? .white : Color(hex: 0x9AA6BD))
        for i in 0..<count {
            let cw = w * (0.5 + rand(i, 11) * 0.5)
            let ch = cw * (0.3 + rand(i, 12) * 0.12)
            let x = rand(i, 13) * (w * 1.1) - w * 0.25
            let y = h * (0.0 + rand(i, 14) * 0.5)
            for lobe in 0..<3 {
                layer.fill(Path(ellipseIn: CGRect(x: x + CGFloat(lobe) * cw * 0.26,
                                                  y: y - (lobe == 1 ? ch * 0.25 : 0),
                                                  width: cw * 0.6, height: ch)),
                           with: .color(base.opacity(opacity + rand(i, 15) * 0.05)))
            }
        }
    }

    private func rain(_ context: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat, count: Int) {
        var streaks = Path()
        for i in 0..<count {
            let x = rand(i, 21) * (w + 30) - 10
            let y = rand(i, 22) * (h + 20) - 10
            let len = 9 + rand(i, 23) * 11
            streaks.move(to: CGPoint(x: x, y: y))
            streaks.addLine(to: CGPoint(x: x - len * 0.15, y: y + len))
        }
        context.stroke(streaks, with: .color(.white.opacity(0.32)), lineWidth: 1.1)
    }

    private func snow(_ context: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat) {
        for i in 0..<38 {
            let x = rand(i, 31) * w, y = rand(i, 32) * h
            let s = 2 + rand(i, 33) * 3.5
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: s, height: s)),
                         with: .color(.white.opacity(0.55 + rand(i, 34) * 0.3)))
        }
    }

    private func fog(_ context: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat) {
        var layer = context
        layer.addFilter(.blur(radius: 16))
        for i in 0..<4 {
            let y = h * (0.2 + CGFloat(i) * 0.2)
            layer.fill(Path(roundedRect: CGRect(x: -w * 0.1 + rand(i, 41) * w * 0.2, y: y, width: w * 1.0, height: h * 0.1),
                            cornerRadius: h * 0.05),
                       with: .color(.white.opacity(0.22)))
        }
    }

    /// A jagged bolt with a soft glow, high in the widget so it doesn't sit over the text.
    private func bolt(_ context: inout GraphicsContext, _ w: CGFloat, _ h: CGFloat) {
        var path = Path()
        var x = w * 0.78
        path.move(to: CGPoint(x: x, y: 0))
        for step in 1...5 {
            x += (rand(step, 51) - 0.5) * w * 0.14
            path.addLine(to: CGPoint(x: x, y: h * 0.5 * CGFloat(step) / 5))
        }
        var glow = context
        glow.addFilter(.blur(radius: 5))
        glow.stroke(path, with: .color(Color(hex: 0xCFE0FF).opacity(0.7)), lineWidth: 5)
        context.stroke(path, with: .color(.white.opacity(0.9)),
                       style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
    }

    /// Cheap deterministic pseudo-random number in 0..<1, so the picture is the same every refresh.
    private func rand(_ i: Int, _ k: Int) -> Double {
        let v = sin(Double(i) * 12.9898 + Double(k) * 78.233) * 43758.5453
        return v - floor(v)
    }
}

private extension Color {
    init(hex: UInt32) {
        self = Color(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
