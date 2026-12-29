import AppKit
import SwiftUI

@MainActor
final class MainWindowController {
    private let appState: AppState
    private let presentation: PresentationManager
    private var window: NSWindow?

    init(appState: AppState, presentation: PresentationManager) {
        self.appState = appState
        self.presentation = presentation
    }

    func showAndFocus() {
        ensureWindow()
        guard let window else { return }
        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        // When transitioning from .accessory -> .regular policy, re-assert key/front on next tick.
        Task { @MainActor [weak window] in
            try? await Task.sleep(for: .milliseconds(60))
            guard let window, window.isVisible else { return }
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        }
    }

    func hide() {
        window?.orderOut(nil)
    }

    func close() {
        window?.close()
        window = nil
    }

    private func ensureWindow() {
        guard window == nil else { return }

        let contentView = MainWindowView()
            .environmentObject(appState)
            .environmentObject(presentation)

        let hostingController = NSHostingController(rootView: contentView)
        let window = NSWindow(contentViewController: hostingController)
        window.title = "SpoofDPI"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 600, height: 430)
        window.setContentSize(NSSize(width: 680, height: 470))
        window.center()
        window.setFrameAutosaveName("SpoofDPIMainWindow")

        self.window = window
    }
}
