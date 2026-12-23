import UIKit

/// The frame and time under the finger while seeking.
final class SeekPreviewView: UIView {
    /// The current video's frames; without them there is nothing to preview.
    var storyboard: Storyboard? {
        didSet {
            hide()
            sheets = [:]
        }
    }

    private let imageView = UIImageView()
    private let timeLabel = UILabel()
    private var wanted: [Storyboard.Frame] = []
    /// Only the sheets `wanted` is on: a long video has dozens.
    private var sheets: [URL: UIImage] = [:]
    private var loads: [URL: CancellationToken] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isHidden = true
        isUserInteractionEnabled = false
        backgroundColor = .black
        clipsToBounds = true
        layer.cornerRadius = 6
        layer.borderWidth = 1
        layer.borderColor = UIColor.white.withAlphaComponent(0.8).cgColor
        imageView.contentMode = .scaleToFill
        addSubview(imageView)
        timeLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        timeLabel.textColor = .white
        timeLabel.textAlignment = .center
        timeLabel.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        timeLabel.layer.cornerRadius = 4
        timeLabel.clipsToBounds = true
        addSubview(timeLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        imageView.frame = bounds
        let text = timeLabel.intrinsicContentSize
        let size = CGSize(width: ceil(text.width) + 10, height: ceil(text.height) + 4)
        timeLabel.frame = CGRect(
            x: (bounds.width - size.width) / 2,
            y: bounds.height - size.height - 5,
            width: size.width,
            height: size.height
        )
    }

    func show(at seconds: Double, duration: Double) {
        guard let storyboard else {
            return
        }
        let frames = [
            storyboard.frame(at: seconds, duration: duration),
            storyboard.coarseFrame(at: seconds, duration: duration)
        ].compactMap { $0 }
        timeLabel.text = formatTime(seconds)
        setNeedsLayout()
        isHidden = false
        guard frames != wanted else {
            return
        }
        wanted = frames
        loadSheets()
        render()
    }

    func hide() {
        isHidden = true
        wanted = []
        imageView.image = nil
        loads.values.forEach { $0.cancel() }
        loads = [:]
    }

    /// Loads what the current frame needs and drops the rest, so a fast drag
    /// does not queue up every sheet it passed.
    private func loadSheets() {
        let urls = Set(wanted.map(\.sheet))
        sheets = sheets.filter { urls.contains($0.key) }
        for (url, token) in loads where !urls.contains(url) {
            token.cancel()
            loads[url] = nil
        }
        for url in urls where sheets[url] == nil && loads[url] == nil {
            let size = Storyboard.maxSheetSide
            if let cached = ThumbnailLoader.shared.cachedImage(url: url, maxPixelSize: size) {
                sheets[url] = cached
                continue
            }
            loads[url] = ThumbnailLoader.shared.load(url: url, maxPixelSize: size) { [weak self] in
                self?.finishLoad(of: url, with: $0)
            }
        }
    }

    private func finishLoad(of url: URL, with result: Result<ThumbnailLoadResult, Error>) {
        guard wanted.contains(where: { $0.sheet == url }) else {
            return
        }
        // A failed sheet stays in `loads`, so this drag does not retry it on
        // every move; `hide` clears it for the next one.
        guard case .success(let loaded) = result else {
            return
        }
        loads[url] = nil
        sheets[url] = loaded.image
        render()
    }

    /// The sharp frame when its sheet is here, the coarse one until then.
    private func render() {
        let image = wanted.lazy.compactMap { frame in
            self.sheets[frame.sheet]?.cgImage?.cropping(to: frame.rect)
        }.first
        imageView.image = image.map(UIImage.init(cgImage:))
    }
}

// MARK: - Placement

extension VideoPlayerView {
    /// Above the seek bar and centred on the finger, kept inside the player.
    func showSeekPreview(at progress: Double) {
        guard duration > 0, let ratio = seekPreview.storyboard?.aspectRatio else {
            return
        }
        // On the player rather than among the controls: subtitles and the
        // skip button sit above those, and would cover it.
        if seekPreview.superview == nil {
            addSubview(seekPreview)
        }
        bringSubviewToFront(seekPreview)
        let box = bounds.width < 500
            ? CGSize(width: 144, height: 81) : CGSize(width: 208, height: 117)
        let width = min(box.width, box.height * ratio)
        let size = CGSize(width: width, height: width / ratio)
        let bar = convert(seekBar.frame, from: controlsView)
        let centered = bar.minX + bar.width * CGFloat(progress) - size.width / 2
        seekPreview.frame = CGRect(
            x: max(bar.minX, min(centered, bar.maxX - size.width)),
            y: bar.minY - size.height - 8,
            width: size.width,
            height: size.height
        )
        seekPreview.show(at: progress * duration, duration: duration)
    }
}
