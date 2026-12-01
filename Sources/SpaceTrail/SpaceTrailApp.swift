import AppKit
import SpaceTrailCore
import SwiftUI

@MainActor
final class AppLifecycle: NSObject, NSApplicationDelegate {
    private weak var model: DashboardModel?
    private var openMainWindow: OpenWindowAction?
    private var statusMenu: StatusMenu?
    private var quitConfirmed = false

    func prepare(model: DashboardModel, openWindow: OpenWindowAction, showsMenuBarIcon: Bool) {
        self.model = model
        openMainWindow = openWindow
        setMenuBarVisible(showsMenuBarIcon)
    }

    func setMenuBarVisible(_ visible: Bool) {
        if visible, statusMenu == nil, let model {
            statusMenu = StatusMenu(model: model, openDashboard: { [weak self] section in self?.showDashboard(section) },
                                    quit: { [weak self] in self?.confirmQuit() })
        } else if !visible {
            statusMenu?.remove()
            statusMenu = nil
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        guard statusMenu != nil else { return true }
        sender.setActivationPolicy(.accessory)
        return false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard statusMenu != nil, !hasVisibleWindows else { return true }
        showDashboard(nil)
        return false
    }

    private func showDashboard(_ section: DashboardSection?) {
        NSApp.setActivationPolicy(.regular)
        if let section { model?.selectSection(section) }
        openMainWindow?(id: "main")
        NSApp.activate()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model != nil {
            switch quitRequest.action(confirmed: quitConfirmed, hasMenuBarIcon: statusMenu != nil) {
            case .quit: break
            case .keepInMenuBar:
                Task { self.keepInMenuBar() }
                return .terminateCancel
            case .confirm:
                Task { self.confirmQuit() }
                return .terminateCancel
            }
        }
        guard let registration = model?.backgroundRegistrationTask else { return .terminateNow }
        Task {
            await registration.value
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    /// Quit events arrive as Apple events; ⌘Q and the app menu do not.
    private var quitRequest: QuitRequest {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == AEEventID(kAEQuitApplication) else { return .app }
        let sender = event.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))
            .flatMap { NSRunningApplication(processIdentifier: $0.int32Value)?.bundleIdentifier }
        return sender == "com.apple.dock" ? .dock : .system
    }

    private func keepInMenuBar() {
        let explained = "explainedMenuBarQuit"
        if !UserDefaults.standard.bool(forKey: explained) {
            UserDefaults.standard.set(true, forKey: explained)
            NSApp.activate()
            let alert = NSAlert()
            alert.messageText = "SpaceTrail is still in the menu bar"
            alert.informativeText = "To close it completely, choose Quit Completely from its menu bar icon."
            alert.runModal()
        }
        for window in NSApp.windows where window.isVisible && window.styleMask.contains(.titled) {
            window.close()
        }
        NSApp.setActivationPolicy(.accessory)
    }

    private func confirmQuit() {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Quit SpaceTrail completely?"
        alert.informativeText = model?.wantsBackground == true
            ? "The index keeps updating in the background."
            : "The index stops updating until you open SpaceTrail again."
        alert.addButton(withTitle: "Keep Running")
        alert.addButton(withTitle: "Quit")
        if alert.runModal() == .alertSecondButtonReturn {
            quitConfirmed = true
            NSApp.terminate(nil)
        } else if statusMenu == nil, !NSApp.windows.contains(where: { $0.isVisible && $0.styleMask.contains(.titled) }) {
            // Closing the last window asked to quit; bring it back.
            showDashboard(nil)
        }
    }
}

@main
struct SpaceTrailApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycle.self) private var lifecycle
    @AppStorage("showsMenuBarIcon") private var showsMenuBarIcon = true
    @State private var model = DashboardModel()
    @State private var loginLaunch = LoginLaunch()

    var body: some Scene {
        Window("SpaceTrail", id: "main") {
            MainWindow(model: model, lifecycle: lifecycle, loginLaunch: loginLaunch,
                       showsMenuBarIcon: showsMenuBarIcon)
        }
        .defaultSize(width: 1_100, height: 720)
        .windowResizability(.contentMinSize)

        Settings {
            SettingsView(model: model, loginLaunch: loginLaunch,
                         showsMenuBarIcon: Binding(get: { showsMenuBarIcon }, set: { visible in
                showsMenuBarIcon = visible
                lifecycle.setMenuBarVisible(visible)
            }))
            .environment(\.locale, StorageStyle.locale)
        }
    }
}

private struct MainWindow: View {
    @Environment(\.openWindow) private var openWindow
    let model: DashboardModel
    let lifecycle: AppLifecycle
    let loginLaunch: LoginLaunch
    let showsMenuBarIcon: Bool
    @State private var showingLoginPrompt = false

    var body: some View {
        Group {
            if model.diskAccess == nil { DiskAccessSetupView(model: model) }
            else { DashboardView(model: model) }
        }
        .frame(minWidth: 780, minHeight: 520)
        .environment(\.locale, StorageStyle.locale)
        .onAppear {
            lifecycle.prepare(model: model, openWindow: openWindow, showsMenuBarIcon: showsMenuBarIcon)
        }
        .onChange(of: model.diskAccess, initial: true) { _, access in
            loginLaunch.refresh()
            if access != nil && loginLaunch.shouldOffer { showingLoginPrompt = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginLaunch.refresh()
        }
        .sheet(isPresented: $showingLoginPrompt) {
            LoginLaunchPrompt(launch: loginLaunch)
        }
    }
}
