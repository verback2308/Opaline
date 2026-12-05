import UIKit

// MARK: - Token Refresh

extension SubscriptionsViewController {
    func observeTokenRefresh() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleTokenRefresh),
            name: .tokenDidRefresh,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWatchProgressRefresh),
            name: .watchProgressDidRefresh,
            object: nil
        )
    }

    /// Rows read their progress bar when configured, so redraw the
    /// visible ones; off-screen rows pick it up as they scroll in.
    @objc
    func handleWatchProgressRefresh() {
        guard let visible = tableView.indexPathsForVisibleRows, !visible.isEmpty else {
            return
        }
        tableView.reloadRows(at: visible, with: .none)
    }

    @objc
    func handleTokenRefresh() {
        AppLog.subs("token refreshed → reloading feed")
        resetNewContentState()
        loadInitialContent()
    }

    /// Fires on sign-in too: drop the previous account's history
    /// snapshot so its dots don't leak into the new session.
    private func resetNewContentState() {
        newContentChannelIds = []
        newContentUploads = [:]
        newContentHistoryIds = nil
        newContentHistoryFetchedAt = nil
        locallyWatchedVideoIds = []
        channelBar.setNewContentChannelIds([])
        refreshNewContentDots()
    }
}
