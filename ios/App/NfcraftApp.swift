import SwiftUI
import NfcraftKit

@main
struct NfcraftApp: App {
    @StateObject private var bench: Workbench
    @Environment(\.scenePhase) private var phase

    init() {
        #if DEBUG && targetEnvironment(simulator)
        _bench = StateObject(wrappedValue: Rehearsal.bench())
        #else
        _bench = StateObject(wrappedValue: Workbench(reader: CoreNFCReader()))
        #endif
    }

    var body: some SwiftUI.Scene {
        WindowGroup {
            root
                .environmentObject(bench)
                .tint(.forest)
                .preferredColorScheme(.light)
                .onChange(of: phase) { next in
                    if next == .background { bench.left() }
                }
        }
    }

    @ViewBuilder private var root: some View {
        #if DEBUG && targetEnvironment(simulator)
        if Rehearsal.wantsGallery { Gallery() } else { MainView().overlay { RehearsalSheet() } }
        #else
        MainView()
        #endif
    }
}
