import SwiftUI

@main
struct HearthApp: App {
    @State private var model = AppModel()

    init() {
        // Images are served immutable; a generous cache makes browsing snappy.
        URLCache.shared = URLCache(memoryCapacity: 64 << 20, diskCapacity: 512 << 20)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
        }

        #if os(macOS)
        // Cook mode gets its own window on the Mac so it can sit beside the recipe list.
        WindowGroup("Cook", id: "cook", for: String.self) { $eid in
            if let eid {
                CookView(eid: eid)
                    .environment(model)
            }
        }
        .defaultSize(width: 1000, height: 760)

        Settings {
            SettingsView()
                .environment(model)
                .frame(width: 460)
        }
        #endif
    }
}
