import AppKit
import Combine
import SwiftUI

enum NotchTab: String, CaseIterable, Identifiable {
    case status
    case settings

    var id: String { rawValue }
}

struct NotchGeometry: Equatable {
    let screenFrame: CGRect
    let notchCenterX: CGFloat
    let hasPhysicalNotch: Bool
    let hardwareNotchWidth: CGFloat
    let hardwareNotchHeight: CGFloat

    static let collapsedSideWidth: CGFloat = 12
    static let collapsedTopRadius: CGFloat = 6
    static let collapsedBottomRadius: CGFloat = 10
    static let expandedTopRadius: CGFloat = 14
    static let expandedBottomRadius: CGFloat = 24

    var collapsedBodyWidth: CGFloat {
        hardwareNotchWidth + 2 * Self.collapsedSideWidth
    }

    var collapsedTotalWidth: CGFloat {
        collapsedBodyWidth + 2 * Self.collapsedTopRadius
    }

    var collapsedHeight: CGFloat {
        hardwareNotchHeight
    }

    var expandedBodyWidth: CGFloat {
        let ideal = max(428, hardwareNotchWidth + 208)
        return min(ideal, max(360, screenFrame.width - 48))
    }

    var expandedTotalWidth: CGFloat {
        expandedBodyWidth + 2 * Self.expandedTopRadius
    }

    /// Usable width on each side of the physical camera cutout inside the expanded header.
    var expandedSideWingWidth: CGFloat {
        max(84, (expandedBodyWidth - hardwareNotchWidth) / 2)
    }

    static func resolve() -> NotchGeometry {
        let preferredScreen =
            NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 })
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let screen = preferredScreen else {
            return NotchGeometry(
                screenFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
                notchCenterX: 720,
                hasPhysicalNotch: false,
                hardwareNotchWidth: 180,
                hardwareNotchHeight: 32
            )
        }

        let topInset = screen.safeAreaInsets.top
        if topInset > 0,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea,
           right.minX > left.maxX
        {
            let width = right.minX - left.maxX
            let centerX = (left.maxX + right.minX) / 2
            return NotchGeometry(
                screenFrame: screen.frame,
                notchCenterX: centerX,
                hasPhysicalNotch: true,
                hardwareNotchWidth: width,
                hardwareNotchHeight: topInset
            )
        }

        let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
        let fallbackHeight = min(max(menuBarHeight, 28), 34)
        return NotchGeometry(
            screenFrame: screen.frame,
            notchCenterX: screen.frame.midX,
            hasPhysicalNotch: false,
            hardwareNotchWidth: 176,
            hardwareNotchHeight: fallbackHeight
        )
    }
}

@MainActor
final class NotchModel: ObservableObject {
    @Published var geometry: NotchGeometry = .resolve()
    @Published var isExpanded = false
    @Published var isHovering = false
    @Published var activeTab: NotchTab = .status
    @Published var openedByHover = false

    func expandedHeight(needsSafariSetup: Bool) -> CGFloat {
        switch activeTab {
        case .status:
            return geometry.hardwareNotchHeight + (needsSafariSetup ? 294 : 208)
        case .settings:
            return geometry.hardwareNotchHeight + 278
        }
    }

    func activeVisualSize(needsSafariSetup: Bool) -> CGSize {
        if isExpanded {
            return CGSize(
                width: geometry.expandedTotalWidth,
                height: expandedHeight(needsSafariSetup: needsSafariSetup)
            )
        }
        let peekW: CGFloat = isHovering ? 5 : 0
        return CGSize(
            width: geometry.collapsedTotalWidth + peekW,
            height: geometry.collapsedHeight
        )
    }
}

private final class NotchPanel: NSPanel {
    var allowsKeyFocus = false

    override var canBecomeKey: Bool { allowsKeyFocus }
    override var canBecomeMain: Bool { false }

    // Allow the notch panel to sit flush at screen.frame.maxY above the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

private final class NotchHostingView<Content: View>: NSHostingView<Content> {
    var activeHitSizeProvider: (() -> CGSize)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let size = activeHitSizeProvider?() else {
            return super.hitTest(point)
        }
        // `point` is in `superview` coordinates (unflipped NSThemeFrame/NSNextStepFrame),
        // whereas `self.bounds` is flipped (y=0 at top) on NSHostingView.
        let localPoint = convert(point, from: superview)
        let padding: CGFloat = 6
        let hitWidth = size.width + padding * 2
        let hitHeight = size.height + padding
        let x = (bounds.width - hitWidth) / 2
        let y = isFlipped ? 0 : (bounds.height - hitHeight)
        let activeRect = CGRect(x: x, y: y, width: hitWidth, height: hitHeight)
        guard activeRect.contains(localPoint) else { return nil }
        return super.hitTest(point)
    }
}

@MainActor
final class NotchWindowController {
    private let appState: AppState
    private let presentation: PresentationManager
    private let model = NotchModel()
    private let settings = SettingsStore.shared

    private var panel: NotchPanel?
    private var hoverOpenTask: Task<Void, Never>?
    private var hoverCloseTask: Task<Void, Never>?
    private var shrinkFrameTask: Task<Void, Never>?
    private var lastExpandedAt: ContinuousClock.Instant?

    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var cancellables: Set<AnyCancellable> = []

    init(appState: AppState, presentation: PresentationManager) {
        self.appState = appState
        self.presentation = presentation

        appState.$diagnostics
            .map(\.needsSafariSetup)
            .removeDuplicates()
            .sink { [weak self] needsSetup in
                guard let self, self.panel?.isVisible == true else { return }
                if needsSetup && !self.model.isExpanded {
                    self.expand(byHover: false)
                } else if self.model.isExpanded {
                    self.updatePanelFrame(expanded: true)
                }
            }
            .store(in: &cancellables)
    }

    func show(expandImmediately: Bool = false) {
        model.geometry = .resolve()
        ensurePanel()
        updatePanelFrame(expanded: false)
        panel?.orderFrontRegardless()
        installScreenObserver()

        if expandImmediately {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(50))
                self?.expand(byHover: false)
            }
        }
    }

    func hide() {
        cancelTimers()
        removeInteractionMonitors()
        removeScreenObserver()
        model.isExpanded = false
        model.isHovering = false
        model.openedByHover = false
        lastExpandedAt = nil
        panel?.allowsKeyFocus = false
        panel?.orderOut(nil)
    }

    func toggleExpanded() {
        if model.isExpanded {
            collapse()
        } else {
            expand(byHover: false)
        }
    }

    func expand(byHover: Bool) {
        cancelTimers()
        guard let panel else { return }

        if !model.isExpanded {
            model.geometry = .resolve()
            updatePanelFrame(expanded: true)
            panel.allowsKeyFocus = true
            model.openedByHover = byHover
            lastExpandedAt = ContinuousClock.now
            withAnimation(.spring(response: 0.36, dampingFraction: 0.80)) {
                model.isExpanded = true
            }
            installInteractionMonitors()
        } else if !byHover {
            model.openedByHover = false
        }
    }

    func collapse() {
        cancelTimers()
        removeInteractionMonitors()
        guard model.isExpanded else { return }

        model.openedByHover = false
        panel?.allowsKeyFocus = false
        lastExpandedAt = nil

        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            model.isExpanded = false
            model.isHovering = false
        }

        shrinkFrameTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(360))
            guard !Task.isCancelled, let self, !self.model.isExpanded else { return }
            self.updatePanelFrame(expanded: false)
        }
    }

    func handleHoverChange(_ hovering: Bool) {
        withAnimation(.spring(response: 0.26, dampingFraction: 0.78)) {
            model.isHovering = hovering
        }

        if hovering {
            hoverCloseTask?.cancel()
            hoverCloseTask = nil

            if !model.isExpanded && settings.notchOpenOnHover {
                hoverOpenTask?.cancel()
                hoverOpenTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .milliseconds(160))
                    guard !Task.isCancelled, let self else { return }
                    if self.model.isHovering && !self.model.isExpanded && self.settings.notchOpenOnHover {
                        self.expand(byHover: true)
                    }
                }
            }
        } else {
            hoverOpenTask?.cancel()
            hoverOpenTask = nil

            guard model.isExpanded, model.openedByHover, model.activeTab == .status, !appState.isBusy else {
                return
            }

            // Ignore brief hover flicker immediately after frame resize while the notch unfolds.
            let initialGraceMs: Int
            if let expandedAt = lastExpandedAt, (ContinuousClock.now - expandedAt) < .milliseconds(320) {
                initialGraceMs = 460
            } else {
                initialGraceMs = 340
            }

            hoverCloseTask?.cancel()
            hoverCloseTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(initialGraceMs))
                guard !Task.isCancelled, let self, self.model.isExpanded else { return }
                // Double-check live pointer location with a generous edge cushion before collapsing.
                let mouseInside = self.activeNotchScreenRect().insetBy(dx: -14, dy: -14).contains(NSEvent.mouseLocation)
                if !self.model.isHovering && !mouseInside && !self.hasActivePopupMenu() && !self.appState.isBusy {
                    self.collapse()
                }
            }
        }
    }

    func selectTab(_ tab: NotchTab) {
        // Switching to Settings pins the panel open until outside click / Esc / collapse.
        if tab == .settings {
            model.openedByHover = false
        }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            model.activeTab = tab
        }
        if model.isExpanded {
            updatePanelFrame(expanded: true)
        }
    }

    // MARK: - Panel Setup & Geometry

    private func ensurePanel() {
        guard panel == nil else { return }

        let initialFrame = panelFrame(expanded: false)
        let panel = NotchPanel(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true
        panel.ignoresMouseEvents = false

        let rootView = NotchView(
            model: model,
            onToggleExpand: { [weak self] in self?.toggleExpanded() },
            onCollapse: { [weak self] in self?.collapse() },
            onHoverChange: { [weak self] hovering in self?.handleHoverChange(hovering) },
            onSelectTab: { [weak self] tab in self?.selectTab(tab) }
        )
        .environmentObject(appState)
        .environmentObject(presentation)

        let hostingView = NotchHostingView(rootView: rootView)
        hostingView.sizingOptions = []
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        hostingView.activeHitSizeProvider = { [weak self] in
            guard let self else { return .zero }
            return self.model.activeVisualSize(needsSafariSetup: self.appState.diagnostics.needsSafariSetup)
        }

        panel.contentView = hostingView
        self.panel = panel
    }

    private func panelFrame(expanded: Bool) -> CGRect {
        let g = model.geometry
        if expanded {
            let width = ceil(g.expandedTotalWidth + 48)
            let height = ceil(max(model.expandedHeight(needsSafariSetup: appState.diagnostics.needsSafariSetup), g.hardwareNotchHeight + 310) + 32)
            return CGRect(
                x: round(g.notchCenterX - width / 2),
                y: g.screenFrame.maxY - height,
                width: width,
                height: height
            )
        } else {
            // Horizontal transparent margin lets the left/right side glow diffuse cleanly,
            // while height stays strictly flush with the physical notch (nothing below it).
            let width = ceil(g.collapsedTotalWidth + 44)
            let height = ceil(g.collapsedHeight)
            return CGRect(
                x: round(g.notchCenterX - width / 2),
                y: g.screenFrame.maxY - height,
                width: width,
                height: height
            )
        }
    }

    private func updatePanelFrame(expanded: Bool) {
        guard let panel else { return }
        let target = panelFrame(expanded: expanded)
        if panel.frame != target {
            panel.setFrame(target, display: false)
        }
    }

    private func activeNotchScreenRect() -> CGRect {
        let g = model.geometry
        let size = model.activeVisualSize(needsSafariSetup: appState.diagnostics.needsSafariSetup)
        return CGRect(
            x: g.notchCenterX - size.width / 2,
            y: g.screenFrame.maxY - size.height,
            width: size.width,
            height: size.height
        )
    }

    private func hasActivePopupMenu() -> Bool {
        NSApp.windows.contains { window in
            window !== panel
                && window.isVisible
                && window.level.rawValue >= NSWindow.Level.popUpMenu.rawValue
        }
    }

    // MARK: - Monitors & Observers

    private func installInteractionMonitors() {
        removeInteractionMonitors()

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.model.isExpanded else { return }
                let mouseLocation = NSEvent.mouseLocation
                if !self.activeNotchScreenRect().insetBy(dx: -8, dy: -8).contains(mouseLocation),
                   !self.hasActivePopupMenu()
                {
                    self.collapse()
                }
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, self.model.isExpanded else { return }
                let mouseLocation = NSEvent.mouseLocation
                if !self.activeNotchScreenRect().insetBy(dx: -8, dy: -8).contains(mouseLocation),
                   !self.hasActivePopupMenu()
                {
                    self.collapse()
                }
            }
            return event
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Escape
                MainActor.assumeIsolated {
                    self?.collapse()
                }
                return nil
            }
            return event
        }
    }

    private func removeInteractionMonitors() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }

    private func installScreenObserver() {
        guard screenObserver == nil else { return }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.model.geometry = .resolve()
                self.updatePanelFrame(expanded: self.model.isExpanded)
            }
        }
    }

    private func removeScreenObserver() {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
    }

    private func cancelTimers() {
        hoverOpenTask?.cancel()
        hoverOpenTask = nil
        hoverCloseTask?.cancel()
        hoverCloseTask = nil
        shrinkFrameTask?.cancel()
        shrinkFrameTask = nil
    }
}
