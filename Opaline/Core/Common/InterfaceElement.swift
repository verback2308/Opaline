import Foundation

/// Parts of the interface that can be switched off, each of which costs
/// requests of its own. All on by default; all off is the light app.
enum InterfaceElement: CaseIterable {
    /// Shelf chips over Home. Filling them pulls up to three extra pages.
    case homeChips
    /// The strip of channel circles over Subscriptions.
    case channelBar
    /// "New video" dots on that strip: a feed per channel plus history.
    case newVideoDots
    /// Channel avatars on video cards: up to two requests per card.
    case cardAvatars

    var isOn: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        nonmutating set {
            UserDefaults.standard.set(newValue, forKey: key)
            NotificationCenter.default.post(name: .interfaceElementsDidChange, object: nil)
        }
    }

    var title: String {
        switch self {
        case .homeChips:
            return "settings.row.homeChips".localized
        case .channelBar:
            return "settings.row.channelBar".localized
        case .newVideoDots:
            return "settings.row.newVideoDots".localized
        case .cardAvatars:
            return "settings.row.cardAvatars".localized
        }
    }

    private var key: String {
        switch self {
        case .homeChips:
            return UserDefaultsKeys.Interface.homeChips
        case .channelBar:
            return UserDefaultsKeys.Interface.channelBar
        case .newVideoDots:
            return UserDefaultsKeys.Interface.newVideoDots
        case .cardAvatars:
            return UserDefaultsKeys.Interface.cardAvatars
        }
    }
}

extension Notification.Name {
    static let interfaceElementsDidChange = Notification.Name("interfaceElementsDidChange")
}
