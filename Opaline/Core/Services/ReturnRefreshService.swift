import UIKit

/// Refetches the home and subscriptions feeds when the app comes back after
/// a while, for the watch progress they carry. Progress made on another
/// device reaches this one only through those feeds: the TV history this
/// sign-in can read lists only what played on TV-type clients, and the web
/// history refuses a TV token. Without this, a video finished on the phone
/// showed unwatched here until the next launch or pull-to-refresh.
final class ReturnRefreshService {
    static let shared = ReturnRefreshService()

    /// How long the app has to be away before a return refreshes. Shorter
    /// absences are app switches, and the feeds have barely changed.
    private static let minimumAbsence: TimeInterval = 10 * 60

    private var backgroundedAt: Date?
    private var isRefreshing = false

    func start() {
        let center = NotificationCenter.default
        center.addObserver(
            self,
            selector: #selector(appDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
        center.addObserver(
            self,
            selector: #selector(appWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
    }

    @objc
    private func appDidEnterBackground() {
        backgroundedAt = Date()
    }

    @objc
    private func appWillEnterForeground() {
        guard let since = backgroundedAt,
              Date().timeIntervalSince(since) >= Self.minimumAbsence,
              !isRefreshing,
              OAuthClient.shared.isSignedIn
        else {
            return
        }
        backgroundedAt = nil
        isRefreshing = true
        AppLog.cache("back after a while → refreshing feeds for watch progress")
        BackgroundRefreshService.shared.refresh { [weak self] refreshed in
            self?.isRefreshing = false
            guard refreshed else {
                return
            }
            NotificationCenter.default.post(name: .watchProgressDidRefresh, object: nil)
        }
    }
}

extension Notification.Name {
    /// Posted on the main queue once refreshed feeds may have brought in
    /// new watch progress; lists showing progress bars redraw their rows.
    static let watchProgressDidRefresh = Notification.Name("watchProgressDidRefresh")
}
