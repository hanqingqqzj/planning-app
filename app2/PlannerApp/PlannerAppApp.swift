#if canImport(SwiftUI)
import SwiftUI

@main
struct PlannerAppApp: App {
    var body: some Scene {
        WindowGroup {
            TodayView()
        }
    }
}
#endif
