import AppKit
import Combine
import SwiftUI

@MainActor
final class PresentationManager: ObservableObject {
    static let shared = PresentationManager()

    private weak var appState: AppState?
    private let settings = SettingsStore.shared
    private var notchController: NotchWindowController?
    private var menuBarController: MenuBarController?
    private var mainWindowController: MainWindowController?
    private var cancellables: Set<AnyCancellable> = []
    private var isStarted = false

    private init() {}

    func start(appState: AppState) {
        self.appState = appState
        guard !isStarted else { return }
        isStarted = true

        LoginItemManager.setEnabled(settings.startAtLogin)

        settings.$showDockIcon
            .dropFirst()
            .sink { [weak self] _ in
                self?.syncActivationPolicy()
            }
            .store(in: &cancellables)

        settings.$updateFrequency
            .dropFirst()
            .sink { frequency in
                UpdateController.shared.applyFrequency(frequency)
            }
            .store(in: &cancellables)

        applyCurrentMode(interactiveSwitch: false)
    }

    func switchMode(to mode: AppUIMode) {
        if settings.uiMode != mode {
            settings.uiMode = mode
        }
        // Defer one turn so the triggering SwiftUI button/popover finishes cleanly before teardown.
        Task { @MainActor [weak self] in
            self?.applyCurrentMode(interactiveSwitch: true)
        }
    }

    func handleReopen() {
        switch settings.uiMode {
        case .window:
            showMainWindow()
        case .notch:
            ensureNotchController().show(expandImmediately: true)
        case .menuBar:
            ensureMenuBarController().show(openPopoverImmediately: true)
        }
    }

    func teardown() {
        notchController?.hide()
        menuBarController?.hide()
        mainWindowController?.close()
    }

    private func applyCurrentMode(interactiveSwitch: Bool) {
        let mode = settings.uiMode

        switch mode {
        case .window:
            menuBarController?.hide()
            notchController?.hide()
            syncActivationPolicy()
            showMainWindow()

        case .menuBar:
            mainWindowController?.hide()
            notchController?.hide()
            syncActivationPolicy()
            ensureMenuBarController().show(openPopoverImmediately: interactiveSwitch)

        case .notch:
            menuBarController?.hide()
            mainWindowController?.hide()
            syncActivationPolicy()
            ensureNotchController().show(expandImmediately: interactiveSwitch)
        }
        NSLog("SpoofDPI switched UI mode to: \(mode.rawValue)")
    }

    private func syncActivationPolicy() {
        let shouldShowDock = settings.uiMode == .window || settings.showDockIcon
        DockIconManager.setVisible(shouldShowDock)
    }

    private func showMainWindow() {
        guard let appState else { return }
        if mainWindowController == nil {
            mainWindowController = MainWindowController(appState: appState, presentation: self)
        }
        mainWindowController?.showAndFocus()
    }

    private func ensureMenuBarController() -> MenuBarController {
        if let existing = menuBarController {
            return existing
        }
        guard let appState else {
            fatalError("PresentationManager.start(appState:) must be called before showing menu bar UI.")
        }
        let controller = MenuBarController(appState: appState, presentation: self)
        menuBarController = controller
        return controller
    }

    private func ensureNotchController() -> NotchWindowController {
        if let existing = notchController {
            return existing
        }
        guard let appState else {
            fatalError("PresentationManager.start(appState:) must be called before showing notch UI.")
        }
        let controller = NotchWindowController(appState: appState, presentation: self)
        notchController = controller
        return controller
    }
}
