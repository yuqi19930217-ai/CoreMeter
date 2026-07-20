import AppKit
import CoreGraphics
import CoreMeterCore
import OSLog
import SwiftUI

enum DesktopCardSize: CaseIterable {
    case compact
    case standard
    case large

    var size: NSSize {
        switch self {
        case .compact: return NSSize(width: 236, height: 116)
        case .standard: return NSSize(width: 308, height: 142)
        case .large: return NSSize(width: 420, height: 208)
        }
    }
}

private final class MemoryDetailsPanel: NSPanel {
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        if let onCancel {
            onCancel()
        } else {
            orderOut(nil)
        }
    }
}

@MainActor
private final class MemoryPanelCoordinator {
    private var panel: MemoryDetailsPanel!
    private let store = ProcessMemoryStore()
    private let gap: CGFloat = 10

    init() {
        let size = NSSize(width: 330, height: 420)
        let detailPanel = MemoryDetailsPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel = detailPanel

        detailPanel.isOpaque = false
        detailPanel.backgroundColor = .clear
        detailPanel.hasShadow = true
        detailPanel.hidesOnDeactivate = false
        detailPanel.isFloatingPanel = true
        detailPanel.becomesKeyOnlyIfNeeded = true
        detailPanel.level = .floating
        detailPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        detailPanel.contentView = NSHostingView(
            rootView: MemoryDetailsView(store: store, onClose: { [weak self] in
                self?.hide()
            })
        )
        detailPanel.onCancel = { [weak self] in self?.hide() }
        detailPanel.setContentSize(size)
    }

    var isVisible: Bool { panel.isVisible }

    func toggle(relativeTo anchor: NSWindow) {
        if panel.isVisible {
            hide()
        } else {
            show(relativeTo: anchor)
        }
    }

    func show(relativeTo anchor: NSWindow) {
        reposition(relativeTo: anchor)
        store.start()
        panel.orderFrontRegardless()
    }

    func hide() {
        store.stop()
        panel.orderOut(nil)
    }

    func reposition(relativeTo anchor: NSWindow) {
        guard panel.isVisible || !anchor.frame.isEmpty,
              let screen = anchor.screen ?? NSScreen.main else { return }

        let visible = screen.visibleFrame
        let anchorFrame = anchor.frame
        var x = anchorFrame.maxX + gap
        if x + panel.frame.width > visible.maxX {
            x = anchorFrame.minX - panel.frame.width - gap
        }

        x = min(visible.maxX - panel.frame.width, max(visible.minX, x))
        let preferredY = anchorFrame.maxY - panel.frame.height
        let y = min(visible.maxY - panel.frame.height, max(visible.minY, preferredY))
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
}

@MainActor
private final class DesktopControlPanelCoordinator {
    private var panel: MemoryDetailsPanel!
    private let monitor: SystemMonitor
    private let gap: CGFloat = 10
    private let logger = Logger(
        subsystem: "io.github.yuqi19930217-ai.CoreMeter",
        category: "desktop-control-panel"
    )

    init(state: AppState) {
        monitor = state.monitor
        let size = NSSize(width: 340, height: 408)
        let controlPanel = MemoryDetailsPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel = controlPanel

        controlPanel.isOpaque = false
        controlPanel.backgroundColor = .clear
        controlPanel.hasShadow = true
        controlPanel.hidesOnDeactivate = false
        controlPanel.isFloatingPanel = true
        controlPanel.becomesKeyOnlyIfNeeded = true
        controlPanel.level = .floating
        controlPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        controlPanel.contentView = NSHostingView(
            rootView: MenuPopoverView(
                state: state,
                onClose: { [weak self] in self?.hide() }
            )
        )
        controlPanel.onCancel = { [weak self] in self?.hide() }
        controlPanel.setContentSize(size)
    }

    var isVisible: Bool { panel.isVisible }

    func toggle(relativeTo anchor: NSWindow) {
        panel.isVisible ? hide() : show(relativeTo: anchor)
    }

    func show(relativeTo anchor: NSWindow) {
        reposition(relativeTo: anchor)
        monitor.beginInteractiveSampling()
        panel.orderFrontRegardless()
        logger.info("Desktop control panel shown; visible=\(self.panel.isVisible, privacy: .public), frame=\(NSStringFromRect(self.panel.frame), privacy: .public)")
    }

    func hide() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        monitor.endInteractiveSampling()
        logger.info("Desktop control panel hidden")
    }

    func reposition(relativeTo anchor: NSWindow) {
        guard let screen = anchor.screen ?? NSScreen.main else { return }
        let visible = screen.visibleFrame
        let anchorFrame = anchor.frame
        var x = anchorFrame.maxX + gap
        if x + panel.frame.width > visible.maxX {
            x = anchorFrame.minX - panel.frame.width - gap
        }
        x = min(visible.maxX - panel.frame.width, max(visible.minX, x))
        let preferredY = anchorFrame.maxY - panel.frame.height
        let y = min(visible.maxY - panel.frame.height, max(visible.minY, preferredY))
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
}

@MainActor
final class DesktopPanelCoordinator: NSObject, NSWindowDelegate {
    private let panel: NSPanel
    private let memoryPanel = MemoryPanelCoordinator()
    private let controlPanel: DesktopControlPanelCoordinator
    private let frameKey = "desktopCardFrame.v2"
    private var snapWorkItem: DispatchWorkItem?
    private var isSnapping = false
    private var mouseUpMonitor: Any?
    private var movedSinceMouseDown = false

    init(state: AppState) {
        controlPanel = DesktopControlPanelCoordinator(state: state)
        let size = DesktopCardSize.standard.size
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.minSize = DesktopCardSize.compact.size
        panel.maxSize = DesktopCardSize.large.size
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.delegate = self
        panel.contentView = NSHostingView(
            rootView: DesktopCardView(
                monitor: state.monitor,
                setSize: { [weak self] preset in self?.setSize(preset) },
                toggleMemoryDetails: { [weak self] in self?.toggleMemoryDetails() },
                toggleControlPanel: { [weak self] in self?.toggleControlPanel() }
            )
        )
        panel.setContentSize(size)

        restorePosition()
        mouseUpMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { [weak self] event in
            guard let self, self.movedSinceMouseDown else { return event }
            self.movedSinceMouseDown = false
            self.snapWorkItem?.cancel()
            self.snapToDesktopGrid(animated: true)
            return event
        }
    }

    deinit {
        if let mouseUpMonitor {
            NSEvent.removeMonitor(mouseUpMonitor)
        }
    }

    func show() {
        panel.orderFrontRegardless()
    }

    func hide() {
        memoryPanel.hide()
        controlPanel.hide()
        panel.orderOut(nil)
    }

    func resetPosition() {
        UserDefaults.standard.removeObject(forKey: frameKey)
        panel.setContentSize(DesktopCardSize.standard.size)
        placeAtDefaultPosition()
    }

    func windowDidMove(_ notification: Notification) {
        guard !isSnapping else { return }
        if memoryPanel.isVisible {
            memoryPanel.reposition(relativeTo: panel)
        }
        controlPanel.reposition(relativeTo: panel)
        movedSinceMouseDown = true
        scheduleSnap()
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        snapToDesktopGrid(animated: true)
        if memoryPanel.isVisible {
            memoryPanel.reposition(relativeTo: panel)
        }
        controlPanel.reposition(relativeTo: panel)
    }

    private func toggleMemoryDetails() {
        if !memoryPanel.isVisible {
            controlPanel.hide()
        }
        memoryPanel.toggle(relativeTo: panel)
    }

    private func toggleControlPanel() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard let self else { return }
            if !self.controlPanel.isVisible {
                self.memoryPanel.hide()
            }
            self.controlPanel.toggle(relativeTo: self.panel)
        }
    }

    private func setSize(_ preset: DesktopCardSize) {
        var frame = panel.frame
        frame.origin.y += frame.height - preset.size.height
        frame.size = preset.size
        panel.setFrame(frame, display: true, animate: true)
        snapToDesktopGrid(animated: true)
        if memoryPanel.isVisible {
            memoryPanel.reposition(relativeTo: panel)
        }
        controlPanel.reposition(relativeTo: panel)
    }

    private func scheduleSnap() {
        snapWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.snapToDesktopGrid(animated: true) }
        snapWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: item)
    }

    private func snapToDesktopGrid(animated: Bool = false) {
        guard !isSnapping, let screen = panel.screen ?? NSScreen.main else { return }
        isSnapping = true
        defer { isSnapping = false }

        let visible = screen.visibleFrame
        let edge: CGFloat = 18
        let threshold: CGFloat = 64
        let grid: CGFloat = 32
        var frame = panel.frame

        frame.size.width = min(panel.maxSize.width, max(panel.minSize.width, (frame.width / 8).rounded() * 8))
        frame.size.height = min(panel.maxSize.height, max(panel.minSize.height, (frame.height / 8).rounded() * 8))

        let gridOriginX = visible.minX + edge
        let gridOriginY = visible.minY + edge
        frame.origin.x = gridOriginX + ((frame.minX - gridOriginX) / grid).rounded() * grid
        frame.origin.y = gridOriginY + ((frame.minY - gridOriginY) / grid).rounded() * grid

        if abs(frame.minX - visible.minX) < threshold { frame.origin.x = visible.minX + edge }
        if abs(frame.maxX - visible.maxX) < threshold { frame.origin.x = visible.maxX - frame.width - edge }
        if abs(frame.minY - visible.minY) < threshold { frame.origin.y = visible.minY + edge }
        if abs(frame.maxY - visible.maxY) < threshold { frame.origin.y = visible.maxY - frame.height - edge }

        frame.origin.x = min(visible.maxX - frame.width, max(visible.minX, frame.origin.x))
        frame.origin.y = min(visible.maxY - frame.height, max(visible.minY, frame.origin.y))
        panel.setFrame(frame, display: true, animate: animated)
        if memoryPanel.isVisible {
            memoryPanel.reposition(relativeTo: panel)
        }
        controlPanel.reposition(relativeTo: panel)
        saveFrame()
    }

    private func saveFrame() {
        UserDefaults.standard.set(NSStringFromRect(panel.frame), forKey: frameKey)
    }

    private func restorePosition() {
        guard let saved = UserDefaults.standard.string(forKey: frameKey) else {
            placeAtDefaultPosition()
            return
        }
        let frame = NSRectFromString(saved)
        guard frame.width >= panel.minSize.width,
              frame.height >= panel.minSize.height,
              frame.width <= panel.maxSize.width,
              frame.height <= panel.maxSize.height,
              NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }) else {
            placeAtDefaultPosition()
            return
        }
        panel.setFrame(frame, display: false)
    }

    private func placeAtDefaultPosition() {
        guard let visible = NSScreen.main?.visibleFrame else { return }
        let x = visible.maxX - panel.frame.width - 18
        let y = visible.maxY - panel.frame.height - 18
        panel.setFrameOrigin(NSPoint(x: x, y: y))
        saveFrame()
    }
}
