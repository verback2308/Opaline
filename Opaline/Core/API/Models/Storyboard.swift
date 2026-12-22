import CoreGraphics
import Foundation

/// The sheets of small frames YouTube serves for previewing a seek. Each
/// level covers the whole video at its own frame size, coarsest first.
struct Storyboard {
    /// Where one frame is: the sheet it is on, and its place there in pixels.
    struct Frame: Equatable {
        let sheet: URL
        let rect: CGRect
    }

    private struct Level {
        let index: Int
        let width: Int
        let height: Int
        let count: Int
        let columns: Int
        let rows: Int
        /// Seconds between frames; 0 when they are spread evenly instead.
        let interval: Double
        let name: String
        let signature: String

        var longestSheetSide: Int { max(width * columns, height * rows) }
    }

    /// A larger sheet would be scaled down when decoded, and the frames
    /// would no longer be where the spec says they are.
    static let maxSheetSide = ThumbnailSizing.maximumPixelSize

    private let base: String
    private let coarse: Level
    private let fine: Level

    /// Width over height of a frame.
    var aspectRatio: CGFloat { CGFloat(fine.width) / CGFloat(fine.height) }

    /// `spec` is `base|level|level|…`, a level being
    /// `width#height#count#columns#rows#intervalMs#name#signature`.
    init?(spec: String) {
        let parts = spec.components(separatedBy: "|")
        let levels = parts.dropFirst()
            .enumerated()
            .compactMap { Self.level(from: $0.element, index: $0.offset) }
            .filter { $0.longestSheetSide <= Self.maxSheetSide }
        guard let base = parts.first,
              let coarse = levels.first, let fine = levels.last
        else {
            return nil
        }
        (self.base, self.coarse, self.fine) = (base, coarse, fine)
    }

    private static func level(from text: String, index: Int) -> Level? {
        let fields = text.components(separatedBy: "#")
        let numbers = fields.prefix(6).compactMap(Int.init)
        guard fields.count >= 8, numbers.count == 6,
              numbers.prefix(5).allSatisfy({ $0 > 0 })
        else {
            return nil
        }
        return Level(
            index: index,
            width: numbers[0],
            height: numbers[1],
            count: numbers[2],
            columns: numbers[3],
            rows: numbers[4],
            interval: Double(numbers[5]) / 1_000,
            name: fields[6],
            signature: fields[7]
        )
    }

    /// The sharpest frame for a moment of the video.
    func frame(at seconds: Double, duration: Double) -> Frame? {
        frame(in: fine, at: seconds, duration: duration)
    }

    /// The same moment on the coarsest level, whose few small sheets are
    /// quick to load: something to show until the sharp one is here.
    func coarseFrame(at seconds: Double, duration: Double) -> Frame? {
        frame(in: coarse, at: seconds, duration: duration)
    }

    private func frame(
        in level: Level, at seconds: Double, duration: Double
    ) -> Frame? {
        let interval = level.interval > 0
            ? level.interval : duration / Double(level.count)
        guard interval > 0, seconds.isFinite else {
            return nil
        }
        // Frame n was taken at n intervals. They are up to ten seconds apart,
        // so the nearest one is shown rather than the last one passed.
        let nearest = (seconds / interval).rounded()
        let position = min(max(nearest, 0), Double(level.count - 1))
        let perSheet = level.columns * level.rows
        let (sheet, cell) = Int(position).quotientAndRemainder(dividingBy: perSheet)
        guard let url = url(of: sheet, in: level) else {
            return nil
        }
        return Frame(sheet: url, rect: CGRect(
            x: cell % level.columns * level.width,
            y: cell / level.columns * level.height,
            width: level.width,
            height: level.height
        ))
    }

    private func url(of sheet: Int, in level: Level) -> URL? {
        let name = level.name.replacingOccurrences(of: "$M", with: "\(sheet)")
        let path = base
            .replacingOccurrences(of: "$L", with: "\(level.index)")
            .replacingOccurrences(of: "$N", with: name)
        return URL(string: "\(path)&sigh=\(level.signature)")
    }
}

extension InnertubeClient {
    static func extractStoryboard(_ json: [String: Any]) -> Storyboard? {
        let boards = json["storyboards"] as? [String: Any]
        let renderer = boards?["playerStoryboardSpecRenderer"] as? [String: Any]
        return (renderer?["spec"] as? String).flatMap(Storyboard.init)
    }
}
