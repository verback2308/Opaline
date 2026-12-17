import UIKit

/// Refetches the home and subscriptions feeds when the app comes back after
/// a while, only for the watch progress they carry. Progress made on another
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
        AppLog.cache("back after a while → refetching feeds for watch progress")
        // Fetched for the progress they carry, which parsing stores as it
        // goes, and not cached: a fresh home feed in the cache gets adopted
        // on the next activation, reshuffling the list under the user.
        let feeds = ServiceContainer.feed
        let group = DispatchGroup()
        group.enter()
        feeds.fetchHomeFeed { _ in group.leave() }
        group.enter()
        feeds.fetchSubscriptionFeed { _ in group.leave() }
        group.notify(queue: .main) { [weak self] in
            self?.isRefreshing = false
            NotificationCenter.default.post(name: .watchProgressDidRefresh, object: nil)
        }
    }
}

extension Notification.Name {
    /// Posted on the main queue once refetched feeds may have brought in
    /// new watch progress; video cells redraw their progress bars.
    static let watchProgressDidRefresh = Notification.Name("watchProgressDidRefresh")
}
