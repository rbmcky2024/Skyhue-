//
//  ContentView.swift
//  SkyhueWatch Watch App
//

import SwiftUI

/// Swipe between this watch's location and the cities saved on the iPhone.
struct ContentView: View {
    @Environment(WatchStore.self) private var store
    @Environment(WatchLocation.self) private var location
    @Environment(\.scenePhase) private var scenePhase

    private var pages: [WatchPlace] {
        (location.currentPlace.map { [$0] } ?? []) + store.places
    }

    var body: some View {
        let pages = self.pages
        Group {
            if pages.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "cloud.sun.fill").symbolRenderingMode(.multicolor).font(.title2)
                    Text("Allow location, or add cities in Skyhue Weather on your iPhone.")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                }
                .padding()
            } else {
                TabView {
                    ForEach(pages) { PlaceView(place: $0) }
                }
                .tabViewStyle(.page)
            }
        }
        .onAppear {
            location.start()
            store.publishForComplication(pages.first)
        }
        .onChange(of: pages) { _, new in store.publishForComplication(new.first) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { location.start() }
        }
    }
}

private struct PlaceView: View {
    let place: WatchPlace

    @Environment(WatchStore.self) private var store
    @Environment(WatchWeatherModel.self) private var model

    var body: some View {
        let report = model.report(for: place.id)
        ScrollView {
            if let report {
                ReportView(place: place, report: report)
            } else if case .failed = model.states[place.id] {
                VStack(spacing: 8) {
                    Text(place.name).font(.headline)
                    Text("Weather unavailable").font(.footnote)
                    Button("Try Again") { Task { await model.load(place, imperial: store.imperial, force: true) } }
                }
            } else {
                ProgressView().padding(.top, 40)
            }
        }
        .containerBackground(for: .tabView) {
            LinearGradient(colors: report?.gradient ?? [Color(hex: 0x2F7FD6), Color(hex: 0x7FC4F5)],
                           startPoint: .top, endPoint: .bottom)
                .paletteTint(store.skyPalette)
        }
        .task(id: "\(place.id)-\(place.latitude)-\(place.longitude)-\(store.imperial)") {
            await model.load(place, imperial: store.imperial)
        }
    }
}

private struct ReportView: View {
    let place: WatchPlace
    let report: WatchReport

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                if place.isCurrent { Image(systemName: "location.fill").font(.system(size: 10)) }
                Text(place.name).lineLimit(1)
            }
            .font(.headline)

            Text("\(report.temp)°").font(.system(size: 54, weight: .light))
            Label(report.condition, systemImage: report.symbol)
                .symbolRenderingMode(.multicolor)
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
            Text("H:\(report.high)°  L:\(report.low)°").font(.caption.weight(.medium))

            if let note = report.rainNote {
                Label(note, systemImage: "umbrella.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(hex: 0xBFE6FF))
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            }

            hourly.padding(.top, 8)
            daily.padding(.top, 8)
        }
        .foregroundStyle(.white)
    }

    private var hourly: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("HOURLY", systemImage: "clock").font(.system(size: 10, weight: .semibold)).opacity(0.7)
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(report.hours) { hour in
                        VStack(spacing: 4) {
                            Text(hour.label).font(.caption2.weight(.medium))
                            Image(systemName: hour.symbol).symbolRenderingMode(.multicolor).frame(height: 20)
                            Text(hour.chance >= 20 ? "\(hour.chance)%" : " ")
                                .font(.system(size: 9, weight: .bold)).foregroundStyle(Color(hex: 0x8FD3FF))
                            Text("\(hour.temp)°").font(.footnote.weight(.medium))
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(10)
        .background(.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 14))
    }

    private var daily: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("FORECAST", systemImage: "calendar").font(.system(size: 10, weight: .semibold)).opacity(0.7)
            ForEach(report.days) { day in
                HStack {
                    Text(day.label).font(.footnote).frame(width: 50, alignment: .leading)
                    Image(systemName: day.symbol).symbolRenderingMode(.multicolor).frame(width: 24)
                    Spacer()
                    Text("\(day.low)°").foregroundStyle(.white.opacity(0.65))
                    Text("\(day.high)°").frame(width: 34, alignment: .trailing)
                }
                .font(.footnote)
            }
        }
        .padding(10)
        .background(.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 14))
    }
}
