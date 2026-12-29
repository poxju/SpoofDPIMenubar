import AppKit

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let shared = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = shared
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        UpdateController.shared.configure()
        PresentationManager.shared.start(appState: AppState.shared)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        PresentationManager.shared.handleReopen()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        PresentationManager.shared.teardown()
        AppState.shared.cleanupForTermination()
    }

    // MARK: - Native App Menu

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "SpoofDPI")
        appMenu.addItem(withTitle: "About SpoofDPI", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide SpoofDPI", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Quit SpoofDPI", action: #selector(quitGracefully), keyEquivalent: "q")
        quitItem.target = self
        appMenu.addItem(quitItem)
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // Edit menu (standard shortcuts for text selection/copy)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // Interface menu (quick switch between the 3 UIs)
        let interfaceMenuItem = NSMenuItem()
        let interfaceMenu = NSMenu(title: "Interface")

        let windowItem = NSMenuItem(title: "Window UI", action: #selector(switchToWindowMode), keyEquivalent: "1")
        windowItem.target = self
        interfaceMenu.addItem(windowItem)

        let menuBarItem = NSMenuItem(title: "Menu Bar UI", action: #selector(switchToMenuBarMode), keyEquivalent: "2")
        menuBarItem.target = self
        interfaceMenu.addItem(menuBarItem)

        let notchItem = NSMenuItem(title: "Notch UI", action: #selector(switchToNotchMode), keyEquivalent: "3")
        notchItem.target = self
        interfaceMenu.addItem(notchItem)

        interfaceMenuItem.submenu = interfaceMenu
        mainMenu.addItem(interfaceMenuItem)

        // Window menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    @objc private func switchToWindowMode() {
        PresentationManager.shared.switchMode(to: .window)
    }

    @objc private func switchToMenuBarMode() {
        PresentationManager.shared.switchMode(to: .menuBar)
    }

    @objc private func switchToNotchMode() {
        PresentationManager.shared.switchMode(to: .notch)
    }

    @objc private func quitGracefully() {
        AppState.shared.quitApp()
    }
}
