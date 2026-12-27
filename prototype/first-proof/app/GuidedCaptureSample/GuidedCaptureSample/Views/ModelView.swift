/*
See the LICENSE.txt file for this sample’s licensing information.

Abstract:
PROTOTYPE: the result screen, in place of the sample's automatic Quick Look. Share, view, or go back to the start.
*/

import QuickLook
import SwiftUI

struct ModelView: View {
    let modelFile: URL
    let endCaptureCallback: () -> Void
    @State private var preview: URL?

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Text("Raw scan ready").font(.largeTitle).bold()
            Text(modelFile.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent)
                .font(.footnote.monospaced())
            Text("The photos and log are saved on this phone.").foregroundStyle(.secondary)
            Spacer()
            Button("View in 3D") { preview = modelFile }
                .buttonStyle(.bordered)
            ShareLink("Share the USDZ", item: modelFile)
                .buttonStyle(.bordered)
            Button("Done", action: endCaptureCallback)
                .buttonStyle(.borderedProminent)
        }
        .controlSize(.large)
        .padding(32)
        .quickLookPreview($preview)
    }
}
