import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let state = AppState()
    private var statusItemController: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        state.start()
        statusItemController = StatusItemController(state: state)
    }

    func applicationWillTerminate(_ notification: Notification) {
        state.monitor.stop()
    }
}

@main
struct CoreMeterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            SettingsView(state: appDelegate.state)
        }
    }
}
