import AppKit
import Combine
import SwiftUI

@MainActor
final class MenuBarController: NSObject {
    private let appState: AppState
    private let presentation: PresentationManager

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var hostingController: NSHostingController<AnyView>?
    private var cancellables: Set<AnyCancellable> = []

    private static let autosaveName = "SpoofDPIStatusItem"

    init(appState: AppState, presentation: PresentationManager) {
        self.appState = appState
        self.presentation = presentation
        super.init()

        appState.$isRunning
            .combineLatest(appState.$lastError)
            .receive(on: RunLoop.main)
            .sink { [weak self] running, error in
                self?.updateButtonStatus(isRunning: running, hasError: error != nil)
            }
            .store(in: &cancellables)
    }

    func show(openPopoverImmediately: Bool = false) {
        // Clear any stale visibility flags (such as from earlier MenuBarExtra) that could hide the icon.
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "NSStatusItem Visible \(Self.autosaveName)")
        defaults.removeObject(forKey: "NSStatusItem VisibleCC \(Self.autosaveName)")
        defaults.removeObject(forKey: "NSStatusItem Visible Item-0")
        defaults.removeObject(forKey: "NSStatusItem VisibleCC Item-0")

        if statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.autosaveName = Self.autosaveName
            item.behavior = []
            if let button = item.button {
                if let icon = NSImage(named: "MenuBarIcon") {
                    icon.isTemplate = true
                    icon.size = NSSize(width: 18, height: 18)
                    button.image = icon
                } else {
                    button.image = NSImage(systemSymbolName: "shield.lefthalf.filled", accessibilityDescription: "SpoofDPI")
                    button.image?.isTemplate = true
                }
                button.target = self
                button.action = #selector(togglePopover(_:))
                button.sendAction(on: [.leftMouseUp, .rightMouseUp])
                button.setAccessibilityLabel(appState.isRunning ? "SpoofDPI Connected" : "SpoofDPI")
                button.toolTip = appState.isRunning ? "SpoofDPI — Connected" : (appState.lastError != nil ? "SpoofDPI — Error" : "SpoofDPI — Idle")
            }
            statusItem = item
        }

        statusItem?.isVisible = true

        if openPopoverImmediately {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(140))
                self?.openPopover()
            }
        }
    }

    func hide() {
        popover?.performClose(nil)
        popover = nil
        hostingController = nil
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    func openPopover() {
        guard let item = statusItem, let button = item.button else { return }
        item.isVisible = true
        let pop = ensurePopover()
        updatePopoverSize(pop)
        if !pop.isShown {
            pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
            pop.contentViewController?.view.window?.makeKey()
        }
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button else { return }
        let pop = ensurePopover()
        if pop.isShown {
            pop.performClose(sender)
        } else {
            updatePopoverSize(pop)
            pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
            pop.contentViewController?.view.window?.makeKey()
        }
    }

    private func ensurePopover() -> NSPopover {
        if let existing = popover {
            return existing
        }
        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true

        let rootView = AnyView(
            MenuBarPopoverView()
                .environmentObject(appState)
                .environmentObject(presentation)
        )
        let hosting = NSHostingController(rootView: rootView)
        hosting.sizingOptions = .preferredContentSize
        pop.contentViewController = hosting

        self.hostingController = hosting
        self.popover = pop
        updatePopoverSize(pop)
        return pop
    }

    private func updatePopoverSize(_ pop: NSPopover) {
        guard let hosting = hostingController else { return }
        let fitted = hosting.sizeThatFits(in: NSSize(width: PopoverLayout.width, height: 600))
        let width = max(PopoverLayout.width, fitted.width)
        let height = max(PopoverLayout.contentHeight + 130, fitted.height)
        pop.contentSize = NSSize(width: width, height: height)
    }

    private func updateButtonStatus(isRunning: Bool, hasError: Bool) {
        statusItem?.button?.setAccessibilityLabel(isRunning ? "SpoofDPI Connected" : "SpoofDPI")
        if hasError {
            statusItem?.button?.toolTip = "SpoofDPI — Can't run"
        } else if isRunning {
            statusItem?.button?.toolTip = "SpoofDPI — Connected"
        } else {
            statusItem?.button?.toolTip = "SpoofDPI — Idle"
        }
    }
}
