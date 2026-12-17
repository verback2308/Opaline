import Foundation

/// Home shelf titles the user dropped out of the feed.
///
/// The server names shelves per locale and invents per-video ones
/// ("More like <video>"), so a title list only catches the recurring
/// rows — which is exactly what it is for.
enum HiddenShelves {
    static var titles: [String] {
        UserDefaults.standard.stringArray(
            forKey: UserDefaultsKeys.Feed.hiddenShelves
        ) ?? []
    }

    static func isHidden(_ title: String?) -> Bool {
        guard let title else {
            return false
        }
        return titles.contains(title)
    }

    static func hide(_ title: String) {
        guard !titles.contains(title) else {
            return
        }
        store(titles + [title])
    }

    /// Brings a shelf back. The feed it was filtered out of has to be
    /// refetched, so this is the side that notifies.
    static func show(_ title: String) {
        store(titles.filter { $0 != title })
        NotificationCenter.default.post(
            name: .hiddenShelvesDidChange, object: nil
        )
    }

    private static func store(_ list: [String]) {
        UserDefaults.standard.set(
            list, forKey: UserDefaultsKeys.Feed.hiddenShelves
        )
    }
}

extension Notification.Name {
    /// A hidden shelf was brought back — Home refetches.
    static let hiddenShelvesDidChange = Notification.Name(
        "hiddenShelvesDidChange"
    )
}
