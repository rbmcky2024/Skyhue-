//
//  SkyhueWatchApp.swift
//  SkyhueWatch Watch App
//

import SwiftUI

@main
struct SkyhueWatchApp: App {
    @State private var store = WatchStore()
    @State private var location = WatchLocation()
    @State private var weather = WatchWeatherModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .environment(location)
                .environment(weather)
        }
    }
}
