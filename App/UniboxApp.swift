import SwiftUI

@main
struct UniboxApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Appearance.key) private var appearance = Appearance.system

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(model.player)
                .environment(model.transcripts)
                .environment(model.router)
                .background(TouchObserving())
                .onAppear { appearance.apply() }
                .onChange(of: appearance) { _, appearance in appearance.apply() }
                .task { await model.start() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { appearance.apply() }
                    model.scenePhaseChanged(isActive: phase == .active, isBackground: phase == .background)
                }
        }
    }
}
