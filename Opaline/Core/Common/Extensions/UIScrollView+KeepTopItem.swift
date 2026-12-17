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
            // After a width change the table only has estimates for the rows
            // above the target, so `scrollToRow` would land rows short.
            // Switch to exact heights for good: restoring the estimate
            // re-estimates the rows above and the offset lands rows past.
            // ponytail: all rows measured on reload after the first rotation;
            // heights are memoized, revisit if a table gets thousands of rows.
            table?.estimatedRowHeight = 0
            self.layoutIfNeeded()
            table?.scrollToRow(at: top, at: .top, animated: false)
            grid?.scrollToItem(at: top, at: .top, animated: false)
        }
    }
}
