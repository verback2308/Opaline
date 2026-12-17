import UIKit

/// Holds transcoding while the app is in the background. iOS takes the
/// hardware encoder away there, so frames encoded then are lost, and a chunk
/// that fails makes the player drop what it had buffered. Waiting instead
/// leaves the request open; it is answered once the app is back.
final class AV1ForegroundGate {
    static let shared = AV1ForegroundGate()

    private let condition = NSCondition()
    private var inBackground = false
    private var openSessions = 0
    private var observers: [NSObjectProtocol] = []

    /// Whether a software AV1 stream is playing. After a long background
    /// its player can come back stuck (slideshow, no sound): see
    /// `WatchViewController.appWillEnterForeground`.
    var isTranscoding: Bool {
        condition.lock()
        defer { condition.unlock() }
        return openSessions > 0
    }

    private init() {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(
                forName: UIApplication.didEnterBackgroundNotification,
                object: nil,
                queue: nil
            ) { [weak self] _ in
                self?.set(background: true)
            },
            center.addObserver(
                forName: UIApplication.willEnterForegroundNotification,
                object: nil,
                queue: nil
            ) { [weak self] _ in
                self?.set(background: false)
            }
        ]
        // First used from a transcode thread, perhaps already in the
        // background: take the current state from the main thread, where
        // the notifications above also arrive, so the order holds.
        DispatchQueue.main.async { [weak self] in
            if UIApplication.shared.applicationState == .background {
                self?.set(background: true)
            }
        }
    }

    /// Blocks the calling (transcode) thread while the app is in the
    /// background, unless the work is cancelled meanwhile.
    func waitForForeground(unless cancel: CancelFlag) {
        condition.lock()
        while inBackground, !cancel.isRaised {
            condition.wait(until: Date(timeIntervalSinceNow: 0.5))
        }
        condition.unlock()
    }

    func sessionOpened() {
        condition.lock()
        openSessions += 1
        condition.unlock()
    }

    func sessionClosed() {
        condition.lock()
        openSessions = max(openSessions - 1, 0)
        condition.unlock()
    }

    private func set(background: Bool) {
        condition.lock()
        inBackground = background
        condition.broadcast()
        condition.unlock()
    }
}
