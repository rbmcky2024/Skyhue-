import SwiftUI
import UserNotifications

/// App preferences. New options belong here.
struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var testMessage: String?

    private var notificationsDenied: Bool { notificationStatus == .denied }

    private let notificationFooter = "Checked in the background whenever iOS allows, usually every 15–30 minutes or less often, so alerts can arrive late. Rain alerts use your last known location."

    private func refreshNotificationStatus() async {
        notificationStatus = await NotificationService.authorizationStatus()
    }

    private func sendTest() {
        testMessage = nil
        Task {
            let result = await NotificationService.sendTest()
            await refreshNotificationStatus()
            testMessage = result == .sent
                ? "Sent. It should appear in a few seconds."
                : "Notifications are off for Skyhue Weather. Turn them on in the Settings app first."
        }
    }

    /// A small preview of the sky (daytime, partly cloudy) in a palette; tap to choose it.
    private func paletteSwatch(_ palette: SkyPalette) -> some View {
        let selected = settings.skyPalette == palette
        return Button {
            settings.skyPalette = palette
        } label: {
            VStack(spacing: 6) {
                LinearGradient(colors: SkyTheme.partlyCloudy.colors(daylight: true), startPoint: .top, endPoint: .bottom)
                    .skyPalette(palette)
                    .frame(height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(selected ? Color.white : .white.opacity(0.15), lineWidth: selected ? 2.5 : 1)
                    )
                    .overlay(alignment: .bottomTrailing) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.black, .white)
                                .padding(4)
                        }
                    }
                Text(palette.label).font(.caption).foregroundStyle(.primary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(palette.label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// Asks for permission when a toggle is switched on; `revert` flips the toggle back if it's refused.
    private func enableNotifications(revert: @escaping () -> Void) {
        Task {
            if await NotificationService.requestAuthorization() {
                NotificationService.scheduleRefresh()
            } else {
                revert()
            }
            await refreshNotificationStatus()
        }
    }

    var body: some View {
        @Bindable var settings = settings

        NavigationStack {
            Form {
                // Every row sits on the same Tinted or Glass panel as the forecast cards.
                Group {
                    Section {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 14) {
                            ForEach(SkyPalette.allCases) { palette in
                                paletteSwatch(palette)
                            }
                        }
                        .padding(.vertical, 6)
                    } header: {
                        Text("Color Scheme")
                    } footer: {
                        Text("Re-tints the sky behind the forecast. Conditions still show: storms stay dark, clear skies stay bright.")
                    }

                    Section {
                        Picker("Cards", selection: $settings.cardStyle) {
                            ForEach(CardStyle.allCases) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        Toggle("Weather effects", isOn: $settings.weatherEffects)
                        Toggle("Lightning haptics", isOn: $settings.weatherHaptics)
                    } header: {
                        Text("Style")
                    } footer: {
                        Text("Tinted gives solid, rounded cards in a bold color that changes with the weather (deep blue in rain, bright blue on a clear day, violet in storms); Glass is see-through frosted glass. Weather effects put raindrops on the cards in rain, frost in snow, and a glow behind the temperature on very hot days. Haptics thump when lightning strikes.")
                    }

                    Section("Units") {
                        Picker("Temperature & measurements", selection: $settings.unitChoice) {
                            ForEach(UnitChoice.allCases) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }

                    Section("Precipitation") {
                        Picker("Precipitation", selection: $settings.precipitationUnit) {
                            ForEach(PrecipitationUnit.allCases) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }

                    Section {
                        if notificationsDenied {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Notifications are off for Skyhue Weather", systemImage: "bell.slash.fill")
                                    .font(.subheadline.weight(.semibold))
                                Text("Turn them on in the Settings app to get weather alerts.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                Button("Open Settings") {
                                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            .padding(.vertical, 4)
                        }

                        Toggle("Severe weather alerts", isOn: $settings.notifySevereAlerts)
                            .disabled(notificationsDenied)
                        Toggle("Rain starting soon", isOn: $settings.notifyRainSoon)
                            .disabled(notificationsDenied)

                        Button { sendTest() } label: {
                            Label("Send a test notification", systemImage: "bell.badge")
                        }
                        if let testMessage {
                            Text(testMessage).font(.footnote).foregroundStyle(.secondary)
                        }
                    } header: {
                        Text("Notifications")
                    } footer: {
                        Text(notificationFooter)
                    }

                    Section("About") {
                        LabeledContent("Version", value: Bundle.main.object(
                            forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
                        Link("RKB Creative", destination: URL(string: "https://rkbcreative.com")!)
                        Link("Weather data legal", destination: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!)
                        Link("Air quality by Open-Meteo", destination: URL(string: "https://open-meteo.com")!)
                    Link("Sky photos by Mollyroselee, Engin_Akyurt, ELG21 and Pexels, from Pixabay",
                         destination: URL(string: "https://pixabay.com")!)
                    }
                }
                .listRowBackground(SectionRowBackground())
            }
            .scrollContentBackground(.hidden) // the sky behind the sheet shows through
            .fontDesign(.rounded)
            .toolbarBackground(.hidden, for: .navigationBar)
            .task { await refreshNotificationStatus() }
            // Coming back from the Settings app after changing permission.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await refreshNotificationStatus() } }
            }
            .onChange(of: settings.notifySevereAlerts) { _, on in
                if on { enableNotifications { settings.notifySevereAlerts = false } }
            }
            .onChange(of: settings.notifyRainSoon) { _, on in
                if on { enableNotifications { settings.notifyRainSoon = false } }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
