<p align="center">
  <img src="docs/icon.png" width="96" alt="Skyhue icon">
</p>

<h1 align="center">Skyhue Weather</h1>

<p align="center">
  <img src="docs/screenshots/skyhue-today.jpg" width="200" alt="Today view">
  <img src="docs/screenshots/skyhue-rain.jpg" width="200" alt="Rain with next-hour alert">
  <img src="docs/screenshots/skyhue-humidity.jpg" width="200" alt="Humidity detail chart">
  <img src="docs/screenshots/skyhue-settings.jpg" width="200" alt="Color schemes and settings">
</p>

A calm, photo-backed weather app for iPhone and Apple Watch, built entirely in SwiftUI.

Skyhue shows the current conditions over a live sky photo that matches the weather, with an hourly time scrubber, a next-hour precipitation view, air quality, wind, alerts and detailed metrics. It includes Home Screen widgets, an Apple Watch app and a watch complication.

Made by [RKB Creative](https://rkbcreative.com).

## Features

- **Sky backgrounds** that change with the conditions and time of day
- **Time scrubber** to slide through the hourly forecast
- **Next hour** precipitation chart
- **Air quality, wind, alerts** and a details grid with drill-down charts
- **Saved cities** with city search
- **Widgets** (iOS) and a **watchOS app + widget**, synced through an App Group and WatchConnectivity
- **Weather notifications**
- No accounts, no ads, no analytics, no server

## Tech

- Swift and SwiftUI, Swift Charts, WidgetKit, WatchConnectivity
- [Apple WeatherKit](https://developer.apple.com/weatherkit/) for forecasts
- [Open-Meteo](https://open-meteo.com) air-quality API (free, no key required)

## Project layout

```
Skyhue/                   iOS app
  App/                    App entry point
  Design/                 Glass cards, sky background, layout helpers
  Features/               Weather, Detail, Cities, Settings screens
  Models/                 Settings, saved places
  Services/               Weather, location, notifications, widget and watch sync
SkyhueWidget/             iOS widgets
SkyhueWatch Watch App/    watchOS app
SkyhueWatchWidget/        watchOS widget / complication
```

## Building it yourself

Requirements: Xcode 16 or later and an Apple Developer account (WeatherKit needs one).

1. Clone the repo and open `Skyhue.xcodeproj`.
2. For each target, set **Signing & Capabilities → Team** to your own team and change the bundle identifiers from `com.rkbcreative.Skyhue…` to your own.
3. Change the App Group `group.com.rkbcreative.Skyhue` in the four `.entitlements` files (and in the code that reads it) to a group you own.
4. Enable **WeatherKit** for your App ID in the Apple Developer portal (Certificates, Identifiers & Profiles → your App ID → App Services → WeatherKit). It can take a little while to activate.
5. Build and run.

## Licenses

- **Code:** MIT. See [LICENSE](LICENSE).
- **Sky and cloud photos** in the asset catalogs are from [Pixabay](https://pixabay.com) (by Mollyroselee, Engin_Akyurt, ELG21 and Pexels) and are covered by the [Pixabay Content License](https://pixabay.com/service/license-summary/), not the MIT license. Don't redistribute them on their own.
- **App name and icon** ("Skyhue", "Skyhue Weather") belong to RKB Creative. If you publish your own app from this code, please use a different name and icon.
- Weather data © Apple Weather. See [Apple's data sources](https://weatherkit.apple.com/legal-attribution.html).

## Privacy

See [PRIVACY_POLICY.md](PRIVACY_POLICY.md).

## Contributing

Issues and pull requests are welcome. If you find a bug or have an idea, open an issue describing it and, for code changes, a pull request against `main`.
