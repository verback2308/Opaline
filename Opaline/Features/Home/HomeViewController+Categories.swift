import UIKit

// MARK: - Category chips & shelf drain

extension HomeViewController {
    func observeSignOut() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSignOut),
            name: .userDidSignOut,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleLayoutSettingChange),
            name: .homeLayoutSettingDidChange,
            object: nil
        )
    }

    /// Rebuilds the feed in the new layout from session caches.
    @objc
    private func handleLayoutSettingChange() {
        selectCategory(at: selectedCategoryIndex)
    }

    func setupEmptyViews() {
        view.addSubview(errorLabel)
        view.addSubview(signInEmptyView)
        NSLayoutConstraint.activate([
            errorLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            errorLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            errorLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 32),
            errorLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -32),

            signInEmptyView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            signInEmptyView.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -40),
            signInEmptyView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 40),
            signInEmptyView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -40)
        ])
    }

    /// Runs inside the top-bar hide/show animation — the chips slide
    /// away together with the navigation bar.
    func applyChipBarHidden(_ hidden: Bool) {
        chipBar.alpha = hidden ? 0 : 1
        chipBar.transform = hidden
            ? CGAffineTransform(
                translationX: 0,
                y: -ChipBarView.preferredHeight
            )
            : .identity
    }

    func setupChipBar() {
        rebuildChips()
        chipBar.onSelect = { [weak self] index in
            self?.selectCategory(at: index)
        }
        chipBar.onLongPress = { [weak self] index in
            self?.confirmHideShelf(at: index)
        }
        topBarHider.onChange = { [weak self] hidden in
            self?.applyChipBarHidden(hidden)
        }
        view.addSubview(chipBar)
        NSLayoutConstraint.activate([
            chipBar.topAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.topAnchor
            ),
            chipBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            chipBar.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        applyChipBarVisibility()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleInterfaceElementsChange),
            name: .interfaceElementsDidChange,
            object: nil
        )
    }

    private func applyChipBarVisibility() {
        let isOn = InterfaceElement.homeChips.isOn
        chipBar.isHidden = !isOn
        let inset = isOn ? ChipBarView.preferredHeight : 0
        collectionView?.contentInset.top = inset
        collectionView?.scrollIndicatorInsets.top = inset
    }

    @objc
    private func handleInterfaceElementsChange() {
        applyChipBarVisibility()
        if !InterfaceElement.homeChips.isOn {
            endChipDiscovery()
            // Without the chips there is no way back from a filtered feed.
            if selectedCategoryIndex != 0 {
                chipBar.setSelected(0)
                selectCategory(at: 0)
            }
        }
        collectionView?.reloadData()
    }

    func selectCategory(at index: Int) {
        guard categories.indices.contains(index),
              categories[index].kind != .placeholder
        else {
            return
        }
        let category = categories[index]
        selectedCategoryIndex = index
        feedGeneration += 1
        errorLabel.isHidden = true
        signInEmptyView.isHidden = true
        scrollToTop()
        switch category.kind {
        case .feed:
            showAllFeed()
        case .shelf:
            endChipDiscovery()
            enterShelfChip(category.label)
        case .destination(let browseId):
            endChipDiscovery()
            showDestination(browseId)
        case .placeholder:
            break
        }
    }

    private func showAllFeed() {
        selectedShelfTitle = nil
        chipTokens = []
        if feedRuns.isEmpty {
            showSkeleton()
            loadCachedOrFetchFeed()
        } else {
            restoreAllFeed()
        }
    }

    private func showDestination(_ browseId: String) {
        selectedShelfTitle = nil
        chipTokens = []
        if let cached = categoryCache[browseId] {
            AppLog.home("category \(browseId) cache-hit")
            setPage(cached)
            return
        }
        showSkeleton()
        loadCategory(browseId)
    }

    func showSkeleton() {
        setPage(FeedPage(videos: [], continuation: nil))
        isLoadingInitial = true
        collectionView?.reloadData()
    }

    func loadCategory(_ browseId: String) {
        let t0 = Date()
        let generation = feedGeneration
        AppLog.home("category \(browseId) fetch start")
        service.fetchCategoryFeed(browseId: browseId) { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.feedGeneration == generation else {
                    return
                }
                let ms = Int(Date().timeIntervalSince(t0) * 1_000)
                self.spinner.stopAnimating()
                self.endRefreshing()
                switch result {
                case .success(let page):
                    AppLog.home("category done \(ms)ms videos=\(page.videos.count)")
                    self.categoryCache[browseId] = page
                    self.setPage(page)
                case .failure(let err):
                    AppLog.home("category failed \(ms)ms: \(err)")
                    self.setPage(FeedPage(videos: [], continuation: nil))
                    self.errorLabel.isHidden = false
                }
            }
        }
    }

    func resetShelfDrain() {
        shelfQueue = []
        isDrainingShelves = false
        drainTitle = nil
    }

    /// Stashes the page's per-shelf tokens, backfills the page
    /// continuation from the queue once the section list is
    /// exhausted, and feeds the chip/run accumulators.
    func enqueueShelves(from incoming: FeedPage) -> FeedPage {
        var page = filteringHiddenShelves(incoming)
        if let shelves = page.shelfContinuations {
            shelfQueue.append(contentsOf: shelves)
        }
        if isDrainingShelves {
            page = labelingDrainedShelf(page)
        }
        let result = backfilled(page)
        recordRuns(from: result)
        updateChips(from: result)
        allContinuation = result.continuation
        return result
    }

    /// A drained shelf's continuation returns bare tiles: the shelf that
    /// named them is no longer in the response, so the title (and with it
    /// the shorts flag and the hidden check) comes from the shelf being
    /// drained.
    private func labelingDrainedShelf(_ page: FeedPage) -> FeedPage {
        var page = page
        if HiddenShelves.isHidden(drainTitle) {
            page.videos = []
        }
        if drainTitle?.lowercased() == "shorts" {
            page.videos = page.videos.map { video in
                var short = video
                short.isShort = true
                return short
            }
        }
        if page.shelves == nil, !page.videos.isEmpty {
            page.shelves = [
                FeedShelf(title: drainTitle, count: page.videos.count)
            ]
        }
        // Shelves are topical rows — rotate this shelf's token to the
        // back of the queue so consecutive fetches alternate topics
        // instead of draining one row into a wall of it.
        if let next = page.continuation {
            shelfQueue.append(
                ShelfContinuation(title: drainTitle, token: next)
            )
            page.continuation = nil
        }
        return page
    }

    func backfilled(_ page: FeedPage) -> FeedPage {
        guard page.continuation == nil, !shelfQueue.isEmpty else {
            return page
        }
        AppLog.home(
            "section list exhausted → draining shelf queue"
                + " (\(shelfQueue.count) left)"
        )
        var page = page
        let next = shelfQueue.removeFirst()
        drainTitle = next.title
        page.continuation = next.token
        isDrainingShelves = true
        return page
    }
}
