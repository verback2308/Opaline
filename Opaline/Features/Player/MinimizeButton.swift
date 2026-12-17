import UIKit

/// Collapses the watch screen to the mini player. Sits on the player, and
/// under it for as long as there is no player yet.
///
/// The tap goes up the responder chain to `WatchViewController`, so neither
/// place has to wire it.
final class MinimizeButton: UIButton {
    private static let side: CGFloat = 44

    init() {
        super.init(frame: .zero)
        setImage(
            NavChevron.image(kind: .minimize)?.withRenderingMode(.alwaysTemplate),
            for: .normal
        )
        tintColor = .white
        translatesAutoresizingMaskIntoConstraints = false
        addTarget(nil, action: #selector(WatchViewController.minimizeTapped), for: .touchUpInside)
        addTapFeedback()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Top left, level with the settings button across the bar.
    func install(in container: UIView) {
        container.addSubview(self)
        let safeArea = container.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            centerYAnchor.constraint(equalTo: safeArea.topAnchor, constant: 38),
            leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: 8),
            widthAnchor.constraint(equalToConstant: Self.side),
            heightAnchor.constraint(equalToConstant: Self.side)
        ])
    }
}
