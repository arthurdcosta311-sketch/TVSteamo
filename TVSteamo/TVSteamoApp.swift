//
//  TVSteamoApp.swift
//  TVSteamo
//

import SwiftUI

@main
struct TVSteamoApp: App {
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
    }
}
