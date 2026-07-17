import AppKit
import CoreMeterCore
import ServiceManagement

@MainActor
final class AppState: ObservableObject {
    let monitor = SystemMonitor()

    @Published var desktopCardVisible: Bool {
        didSet {
            UserDefaults.standard.set(desktopCardVisible, forKey: Keys.desktopVisible)
            desktopCardVisible ? panelCoordinator?.show() : panelCoordinator?.hide()
        }
    }

    @Published private(set) var launchAtLoginEnabled = false
    @Published var lastSettingsError: String?

    private var panelCoordinator: DesktopPanelCoordinator?

    init() {
        Self.migrateLegacyDefaultsIfNeeded()
        if UserDefaults.standard.object(forKey: Keys.desktopVisible) == nil {
            desktopCardVisible = true
        } else {
            desktopCardVisible = UserDefaults.standard.bool(forKey: Keys.desktopVisible)
        }
        launchAtLoginEnabled = SMAppService.mainApp.status == .enabled
    }

    func start() {
        monitor.start()
        let coordinator = DesktopPanelCoordinator(monitor: monitor)
        panelCoordinator = coordinator
        if desktopCardVisible {
            coordinator.show()
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginEnabled = SMAppService.mainApp.status == .enabled
            lastSettingsError = nil
        } catch {
            launchAtLoginEnabled = SMAppService.mainApp.status == .enabled
            lastSettingsError = "开机启动设置失败：\(error.localizedDescription)"
        }
    }

    func resetCardPosition() {
        panelCoordinator?.resetPosition()
    }

    private enum Keys {
        static let desktopVisible = "desktopCardVisible"
        static let desktopFrame = "desktopCardFrame.v2"
        static let migratedLegacyDefaults = "migratedLegacyDefaults.v1"
    }

    private static func migrateLegacyDefaultsIfNeeded() {
        let current = UserDefaults.standard
        guard !current.bool(forKey: Keys.migratedLegacyDefaults) else { return }

        if let legacy = UserDefaults(suiteName: "local.macmac.CoreMeter") {
            for key in [Keys.desktopVisible, Keys.desktopFrame] where current.object(forKey: key) == nil {
                if let value = legacy.object(forKey: key) {
                    current.set(value, forKey: key)
                }
            }
        }
        current.set(true, forKey: Keys.migratedLegacyDefaults)
    }
}
