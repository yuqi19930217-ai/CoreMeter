import AppKit
import Combine
import CoreMeterCore
import OSLog
import SwiftUI

@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private let monitor: SystemMonitor
    private let logger = Logger(
        subsystem: "io.github.yuqi19930217-ai.CoreMeter",
        category: "status-item"
    )
    private var snapshotSubscription: AnyCancellable?

    init(state: AppState) {
        monitor = state.monitor
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        statusItem.autosaveName = "CoreMeterStatusItem"
        statusItem.isVisible = true
        logger.info("Menu bar status item created")

        if let button = statusItem.button {
            let configuration = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
            let image = NSImage(
                systemSymbolName: "cpu",
                accessibilityDescription: "CoreMeter CPU"
            )?.withSymbolConfiguration(configuration)
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageOnly
            button.title = ""
            button.toolTip = "CoreMeter 系统性能"
            button.target = self
            button.action = #selector(toggleStatusPopover)
            button.sendAction(on: [.leftMouseUp])
        }

        popover.animates = true
        popover.behavior = .transient
        popover.delegate = self
        popover.contentSize = NSSize(width: 340, height: 408)
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.contentViewController = NSHostingController(
            rootView: MenuPopoverView(
                state: state,
                onClose: { [weak self] in self?.popover.performClose(nil) }
            )
        )

        snapshotSubscription = state.monitor.$liveSnapshot
            .receive(on: RunLoop.main)
            .sink { [weak self] snapshot in
                self?.updateTitle(cpuPercent: snapshot.cpuPercent)
            }

    }

    deinit {
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    @objc private func toggleStatusPopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            logger.info("Opening control panel from menu bar")
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    func popoverWillShow(_ notification: Notification) {
        monitor.beginInteractiveSampling()
    }

    func popoverDidClose(_ notification: Notification) {
        monitor.endInteractiveSampling()
        logger.info("Control panel closed")
    }

    private func updateTitle(cpuPercent: Double?) {
        let cpuText = cpuPercent.map { "\(Int($0.rounded()))%" } ?? "不可用"
        statusItem.button?.toolTip = "CoreMeter · CPU \(cpuText)"
    }
}
