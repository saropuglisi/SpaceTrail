/// Where a request to quit came from, and what to do so the app is not closed by mistake.
public enum QuitRequest: Sendable {
    /// ⌘Q, the app menu, or closing the last window.
    case app
    case dock
    /// Shutdown, logout, macOS "Quit & Reopen", updaters and scripts.
    case system

    public enum Action: Sendable { case quit, keepInMenuBar, confirm }

    public func action(confirmed: Bool, hasMenuBarIcon: Bool) -> Action {
        if confirmed || self == .system { return .quit }
        return hasMenuBarIcon ? .keepInMenuBar : .confirm
    }
}
