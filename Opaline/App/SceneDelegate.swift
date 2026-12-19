import UIKit

/// iOS 13+ only. The app has one scene; its window and all app logic stay on
/// `AppDelegate`, and this forwards the scene lifecycle there. iOS 27 will not
/// launch an app built with its SDK that has not adopted scenes. iOS 12 ignores
/// the scene manifest and keeps the window `didFinishLaunching` creates.
@available(iOS 13.0, *)
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    private var appDelegate: AppDelegate? {
        UIApplication.shared.delegate as? AppDelegate
    }

    var window: UIWindow? {
        get { appDelegate?.window }
        set { appDelegate?.window = newValue }
    }

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else {
            return
        }
        appDelegate?.installWindow(UIWindow(windowScene: windowScene))
        // A link that launched the app: queued until the tab bar is up.
        if let url = connectionOptions.urlContexts.first?.url {
            openDeepLink(url)
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        if let url = URLContexts.first?.url {
            openDeepLink(url)
        }
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        appDelegate?.applicationDidBecomeActive(UIApplication.shared)
    }

    private func openDeepLink(_ url: URL) {
        _ = appDelegate?.application(UIApplication.shared, open: url)
    }
}
