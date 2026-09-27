import UIKit

/// Point size of the player's subtitle overlay. Raw value is what's stored.
enum SubtitleSize: Int, CaseIterable {
    case small = 14
    case medium = 16
    case large = 20
    case extraLarge = 24

    static var current: SubtitleSize {
        get {
            SubtitleSize(
                rawValue: UserDefaults.standard.integer(
                    forKey: UserDefaultsKeys.Player.subtitleFontSize
                )
            ) ?? .medium
        }
        set {
            UserDefaults.standard.set(
                newValue.rawValue, forKey: UserDefaultsKeys.Player.subtitleFontSize
            )
        }
    }

    var font: UIFont {
        UIFont.systemFont(ofSize: CGFloat(rawValue), weight: .semibold)
    }

    var displayName: String {
        switch self {
        case .small:
            return "settings.subtitleSize.small".localized
        case .medium:
            return "settings.subtitleSize.medium".localized
        case .large:
            return "settings.subtitleSize.large".localized
        case .extraLarge:
            return "settings.subtitleSize.extraLarge".localized
        }
    }
}
