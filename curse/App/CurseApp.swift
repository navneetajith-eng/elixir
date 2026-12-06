import SwiftUI

@main
struct CurseApp: App {
    @State private var store: AppStore

    init() {
        #if DEBUG
        let seedDemo = ProcessInfo.processInfo.arguments.contains("-demo")
        #else
        let seedDemo = false
        #endif
        _store = State(initialValue: AppStore(seedDemo: seedDemo))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
        }
    }
}
