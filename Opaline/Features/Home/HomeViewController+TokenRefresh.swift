import UIKit

// MARK: - Token Refresh

extension HomeViewController {
    func observeTokenRefresh() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleTokenRefresh),
            name: .tokenDidRefresh,
            object: nil
        )
    }

    @objc
    func handleTokenRefresh() {
        // A refresh can land mid-playback; don't yank a scrolled feed to the top.
        guard let collectionView, collectionView.contentOffset.y <= 1 else {
            return
        }
        AppLog.home("token refreshed → reloading feed")
        feedGeneration += 1
        selectedCategoryIndex = 0
        chipBar.setSelected(0)
        reloadFeedFromScratch()
    }
}
