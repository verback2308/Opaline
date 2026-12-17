import UIKit

// MARK: - Hidden shelves
//
// Long-pressing a shelf chip drops that shelf out of the feed. The
// filter runs where parsed pages enter the accumulators, so it also
// covers the pages fetched later, and the shelf's own continuation
// tokens never reach the drain queue.

extension HomeViewController {
    func observeHiddenShelves() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleHiddenShelvesChange),
            name: .hiddenShelvesDidChange,
            object: nil
        )
    }

    /// A shelf came back from Settings — its videos were filtered out
    /// of everything accumulated so far, so the feed has to be refetched.
    @objc
    private func handleHiddenShelvesChange() {
        guard isViewLoaded else {
            return
        }
        resetChipState()
        refreshAllFeed()
    }

    /// Drops hidden shelves, their videos and their tokens from a page.
    func filteringHiddenShelves(_ page: FeedPage) -> FeedPage {
        let hidden = Set(HiddenShelves.titles)
        guard !hidden.isEmpty else {
            return page
        }
        var page = page
        page.shelfContinuations = page.shelfContinuations?.filter {
            !hidden.contains($0.title ?? "")
        }
        guard let shelves = page.shelves else {
            return page
        }
        var keptShelves: [FeedShelf] = []
        var keptVideos: [Video] = []
        var index = 0
        for shelf in shelves {
            let end = min(index + shelf.count, page.videos.count)
            if !hidden.contains(shelf.title ?? "") {
                keptShelves.append(shelf)
                keptVideos += page.videos[index..<end]
            }
            index = end
        }
        // Videos past the shelf partition belong to no shelf; keep them.
        page.videos = keptVideos + page.videos.dropFirst(index)
        page.shelves = keptShelves
        return page
    }

    /// Asks before hiding — a long press is easy to trigger by accident.
    func confirmHideShelf(at index: Int) {
        guard categories.indices.contains(index),
              categories[index].isHideable
        else {
            return
        }
        let title = categories[index].label
        let sheet = UIAlertController(
            title: title, message: nil, preferredStyle: .actionSheet
        )
        sheet.addAction(UIAlertAction(
            title: "home.shelf.hide".localized, style: .destructive
        ) { [weak self] _ in
            self?.hideShelf(title)
        })
        sheet.addAction(
            UIAlertAction(title: "common.cancel".localized, style: .cancel)
        )
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = chipBar
            pop.sourceRect = chipBar.bounds
            pop.permittedArrowDirections = .up
        }
        present(sheet, animated: true)
    }

    /// Hides without refetching: the shelf is dropped from what is
    /// already accumulated, and later pages get filtered on arrival.
    private func hideShelf(_ title: String) {
        AppLog.home("hiding shelf \(title)")
        HiddenShelves.hide(title)
        shelfTitles.removeAll { $0 == title }
        feedRuns.removeAll { $0.title == title }
        shelfQueue.removeAll { $0.title == title }
        if selectedShelfTitle == title {
            selectedShelfTitle = nil
            chipTokens = []
            selectedCategoryIndex = 0
        }
        let previous = categories[selectedCategoryIndex]
        rebuildChips()
        if previous.isDestination, categories[selectedCategoryIndex].kind == .feed {
            // The page being viewed was the one hidden.
            selectCategory(at: selectedCategoryIndex)
        } else if categories[selectedCategoryIndex].kind == .feed {
            restoreAllFeed()
        }
    }
}
