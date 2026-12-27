/*
See the LICENSE.txt file for this sample’s licensing information.

Abstract:
The top-level app view.
*/

import RealityKit
import SwiftUI
import os

private let logger = Logger(subsystem: GuidedCaptureSampleApp.subsystem, category: "ContentView")

/// The root of the SwiftUI View graph.
struct ContentView: View {
    @Environment(AppDataModel.self) var appModel

    var body: some View {
        PrimaryView()
            .onAppear(perform: {
                UIApplication.shared.isIdleTimerDisabled = true
            })
            .onDisappear(perform: {
                UIApplication.shared.isIdleTimerDisabled = false
            })
    }
}

/// PROTOTYPE: shown at launch and after each capture. The camera stays off until Start scan.
struct StartView: View {
    @Environment(AppDataModel.self) var appModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("First Proof").font(.largeTitle).bold()
            Text("Throwaway prototype. Captures stay on this phone until you copy or share them.")
                .foregroundStyle(.secondary)
            ForEach(CaptureLog.deviceSummary, id: \.self) { Text($0).font(.footnote.monospaced()) }
            Spacer()
            Button {
                appModel.state = .ready
            } label: {
                Text("Start scan").font(.headline).frame(maxWidth: .infinity).padding(8)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!ObjectCaptureSession.isSupported)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { CaptureLog.logDevice() }
    }
}
