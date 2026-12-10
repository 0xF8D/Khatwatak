// خطوتك — © 0xF8D
// تطبيق الساعة

import SwiftUI
import WatchKit
import WidgetKit

@main
struct KhatwatakWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchDelegate.self) var delegate
    @StateObject private var model = WatchModel.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            WatchRoot()
                .environmentObject(model)
                .environment(\.layoutDirection, WLang.direction)
                .environment(\.locale, WLang.locale)
        }
        .onChange(of: phase) { p in
            if p == .active { model.refresh() }
        }
    }
}

final class WatchDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        WatchModel.shared.start()
        Self.scheduleRefresh()
    }

    static func scheduleRefresh() {
        WKApplication.shared().scheduleBackgroundRefresh(withPreferredDate: Date().addingTimeInterval(15 * 60),
                                                         userInfo: nil) { _ in }
    }

    func handle(_ tasks: Set<WKRefreshBackgroundTask>) {
        for task in tasks {
            if let t = task as? WKApplicationRefreshBackgroundTask {
                WatchModel.shared.refresh {
                    Self.scheduleRefresh()
                    t.setTaskCompletedWithSnapshot(false)
                }
            } else {
                task.setTaskCompletedWithSnapshot(false)
            }
        }
    }
}
