import AVFoundation

/// Reads one player item's error log off the main thread.
///
/// `errorLog()` waits on the media server. When that is stuck, the main thread
/// would wait with it until the watchdog kills the app. A reader per item keeps
/// a stuck read from holding up the next video's.
final class PlayerErrorLogReader {
    let item: AVPlayerItem
    private let queue = DispatchQueue(label: "com.ytvlite.player-error-log", qos: .utility)
    /// Several entries can land before the first is read. Used on `queue`.
    private var readCount = 0

    init(item: AVPlayerItem) {
        self.item = item
    }

    /// Answers on the main thread with the entries not handed over before.
    func readNewEvents(completion: @escaping ([AVPlayerItemErrorLogEvent]) -> Void) {
        queue.async {
            guard let events = self.item.errorLog()?.events else {
                return
            }
            // A shorter log than last time is a new one.
            let known = events.count < self.readCount ? 0 : self.readCount
            let new = Array(events.dropFirst(known))
            self.readCount = events.count
            DispatchQueue.main.async {
                completion(new)
            }
        }
    }
}
