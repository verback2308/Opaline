import UIKit

extension UIScrollView {
    /// Re-anchors the top-most visible row after a size transition.
    /// Row heights follow the width, so a rotation (fullscreen on iPhone)
    /// keeps `contentOffset` but lands it on a different video.
    func keepTopItem(across coordinator: UIViewControllerTransitionCoordinator) {
        let visibleTop = contentOffset.y + adjustedContentInset.top
        guard visibleTop > 1 else {
            return
        }
        let table = self as? UITableView
        let grid = self as? UICollectionView
        let visible = table?.indexPathsForVisibleRows ?? grid?.indexPathsForVisibleItems
        // Rows scrolled under the bars still count as visible; skip them.
        let below = visible?.filter { path in
            let frame = table?.rectForRow(at: path)
                ?? grid?.layoutAttributesForItem(at: path)?.frame
            return (frame?.maxY ?? 0) > visibleTop + 1
        }
        guard let top = below?.min() else {
            return
        }
        coordinator.animate(alongsideTransition: nil) { _ in
            self.layoutIfNeeded()
            table?.scrollToRow(at: top, at: .top, animated: false)
            grid?.scrollToItem(at: top, at: .top, animated: false)
        }
    }
}
