import Foundation

/// Resolves Home cards' menu panels (`ContextMenu`) once each. A card asks
/// for its panel when it shows up, for the channel behind its avatar; by the
/// time the menu opens the answer is already here, so the menu reads it
/// synchronously through `cached(params:)` (#135).
///
/// ponytail: memory-only; a relaunch refetches the panels of the cards it
/// shows. Persist next to `AppCache` if that request count starts to matter.
final class ContextMenuStore {
    static let shared = ContextMenuStore()

    /// Same reason and number as `ChannelInfoStore.maxConcurrentFetches`:
    /// a page of cards must not take every connection to the host.
    private static let maxConcurrentFetches = 3

    private static let menuTimeout: TimeInterval = 1.5

    private var feedService: FeedService?
    private let queue = DispatchQueue(label: "com.ytvlite.context-menu-store")
    /// Everything below is only touched on `queue`.
    private var cache: [String: ContextMenu] = [:]
    private var pending: [String: [(ContextMenu) -> Void]] = [:]
    private var activeFetches = 0
    private var waiting: [String] = []

    private init() {}

    func configure(feedService: FeedService) {
        self.feedService = feedService
    }

    func cached(params: String?) -> ContextMenu? {
        guard let params else {
            return nil
        }
        return queue.sync { cache[params] }
    }

    /// For opening the menu of a card whose avatar, switched off, never asked
    /// for the panel. Calls back once, on main: with the panel in the cache,
    /// or without it when the server is slow — the menu opens either way.
    func prepare(params: String?, completion: @escaping () -> Void) {
        guard let params, cached(params: params) == nil else {
            completion()
            return
        }
        var isDone = false
        let finish = {
            guard !isDone else {
                return
            }
            isDone = true
            completion()
        }
        fetch(params: params) { _ in finish() }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.menuTimeout, execute: finish)
    }

    /// Calls back on main, and only on success.
    func fetch(params: String, completion: @escaping (ContextMenu) -> Void) {
        queue.async {
            if let menu = self.cache[params] {
                DispatchQueue.main.async { completion(menu) }
                return
            }
            guard self.pending[params] == nil else {
                self.pending[params]?.append(completion)
                return
            }
            self.pending[params] = [completion]
            if self.activeFetches < Self.maxConcurrentFetches {
                self.start(params)
            } else {
                self.waiting.append(params)
            }
        }
    }

    /// Call on `queue`.
    private func start(_ params: String) {
        guard let feedService else {
            assertionFailure("ContextMenuStore is not configured")
            return
        }
        activeFetches += 1
        feedService.fetchContextMenu(params: params) { result in
            self.queue.async {
                self.activeFetches -= 1
                let callbacks = self.pending.removeValue(forKey: params) ?? []
                if case .success(let menu) = result {
                    self.cache[params] = menu
                    DispatchQueue.main.async { callbacks.forEach { $0(menu) } }
                }
                if !self.waiting.isEmpty {
                    self.start(self.waiting.removeFirst())
                }
            }
        }
    }
}
