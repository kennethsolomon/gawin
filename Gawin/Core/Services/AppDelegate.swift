import UIKit

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        if let shortcut = options.shortcutItem {
            handleShortcut(shortcut)
        }
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = SceneDelegate.self
        return config
    }

    private func handleShortcut(_ shortcut: UIApplicationShortcutItem) {
        switch shortcut.type {
        case "com.kennethsolomon.gawin.addTask":
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                NotificationCenter.default.post(name: .showAddTask, object: nil)
            }
        case "com.kennethsolomon.gawin.search":
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                NotificationCenter.default.post(name: .showSearch, object: nil)
            }
        default:
            break
        }
    }
}

class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem
    ) async -> Bool {
        switch shortcutItem.type {
        case "com.kennethsolomon.gawin.addTask":
            NotificationCenter.default.post(name: .showAddTask, object: nil)
            return true
        case "com.kennethsolomon.gawin.search":
            NotificationCenter.default.post(name: .showSearch, object: nil)
            return true
        default:
            return false
        }
    }
}
