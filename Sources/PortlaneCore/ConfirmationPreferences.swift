import Foundation

/// Missing preferences retain the existing confirmation behavior.
public enum ConfirmationPreferences {
    public static let quitKey = "confirmQuitPortlane"
    public static let closeKey = "confirmCloseConnections"
    public static let defaultEnabled = true

    public static func confirmsQuit(defaults: UserDefaults = .standard) -> Bool {
        enabled(quitKey, defaults: defaults)
    }
    public static func confirmsClose(defaults: UserDefaults = .standard) -> Bool {
        enabled(closeKey, defaults: defaults)
    }
    private static func enabled(_ key: String, defaults: UserDefaults) -> Bool {
        defaults.object(forKey: key) as? Bool ?? defaultEnabled
    }
    public static func requiresQuitConfirmation(risk: WorkspaceExitRisk?, defaults: UserDefaults = .standard) -> Bool {
        confirmsQuit(defaults: defaults) && risk?.requiresConfirmation == true
    }
}
