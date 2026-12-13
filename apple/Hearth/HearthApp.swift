import SwiftUI
import UserNotifications

@main
struct HearthApp: App {
    @State private var model = AppModel()
    @State private var timers = TimerStore()
    private let notificationDelegate = NotificationDelegate()

    init() {
        // Images are served immutable; a generous cache makes browsing snappy.
        URLCache.shared = URLCache(memoryCapacity: 64 << 20, diskCapacity: 512 << 20)
        UNUserNotificationCenter.current().delegate = notificationDelegate
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(timers)
        }

        #if os(macOS)
        // Cook mode gets its own window on the Mac so it can sit beside the recipe list.
        WindowGroup("Cook", id: "cook", for: String.self) { $eid in
            if let eid {
                CookView(eid: eid)
                    .environment(model)
                .environment(timers)
            }
        }
        .defaultSize(width: 1000, height: 760)

        Settings {
            SettingsView()
                .environment(model)
                .environment(timers)
                .frame(width: 460)
        }
        #endif
    }
}
