import AVKit
import UIKit

// MARK: - Player Observing

extension WatchViewController {
    func startObservingPlayerItem(_ item: AVPlayerItem) {
        statusObservation = item.observe(
            \.status,
            options: [.initial, .new]
        ) { [weak self] observed, _ in
            self?.handlePlayerItemStatusChange(observed)
        }
        addPlayerNotificationObservers(for: item)
    }

    func addPlayerNotificationObservers(
        for item: AVPlayerItem
    ) {
        let nc = NotificationCenter.default
        nc.addObserver(
            self,
            selector: #selector(playerItemDidFailToPlayToEnd(_:)),
            name: .AVPlayerItemFailedToPlayToEndTime,
            object: item
        )
        nc.addObserver(
            self,
            selector: #selector(playerItemNewErrorLogEntry(_:)),
            name: .AVPlayerItemNewErrorLogEntry,
            object: item
        )
        nc.addObserver(
            self,
            selector: #selector(playerItemDidPlayToEnd(_:)),
            name: .AVPlayerItemDidPlayToEndTime,
            object: item
        )
    }

    func stopObservingPlayerItem(
        _ item: AVPlayerItem
    ) {
        let nc = NotificationCenter.default
        nc.removeObserver(
            self,
            name: .AVPlayerItemFailedToPlayToEndTime,
            object: item
        )
        nc.removeObserver(
            self,
            name: .AVPlayerItemNewErrorLogEntry,
            object: item
        )
        nc.removeObserver(
            self,
            name: .AVPlayerItemDidPlayToEndTime,
            object: item
        )
        statusObservation?.invalidate()
        statusObservation = nil
    }

    func handlePlayerItemStatusChange(
        _ item: AVPlayerItem
    ) {
        switch item.status {
        case .readyToPlay:
            didVideoBecomeReady = true
            logReadyToPlay(item)
        case .failed:
            logPlaybackFailure(item)
        case .unknown:
            AppLog.player("player item status unknown")
        @unknown default:
            AppLog.player(
                "player item status unexpected"
            )
        }
    }

    func logReadyToPlay(_ item: AVPlayerItem) {
        if applyRecoverySeekIfNeeded(item) {
            return
        }
        // Not an early return: a switched stream still needs its Now Playing
        // session rebound to the new player below.
        applyResumeSeekIfNeeded()
        let duration = CMTimeGetSeconds(item.duration)
        let tracks = item.tracks
            .map {
                $0.assetTrack?.mediaType.rawValue
                    ?? "?"
            }
            .joined(separator: ",")
        AppLog.player(
            "player item ready:"
                + " duration=\(duration)s"
                + " tracks=[\(tracks)]"
        )
        seekToSavedPositionIfNeeded()
        beginNowPlayingSession(duration: duration)
    }

    private func seekToSavedPositionIfNeeded() {
        guard !didSeekToSavedPosition else {
            return
        }
        didSeekToSavedPosition = true
        guard let player = videoPlayerView?.player else {
            return
        }
        let dur = CMTimeGetSeconds(
            player.currentItem?.duration ?? .zero
        )
        guard let saved = WatchProgressStore.shared.resumeSeconds(
            forVideoId: initialVideo.id, duration: dur
        ) else {
            return
        }
        // A segment submitted since the last watch can cover the saved
        // position: land after it rather than in it.
        let pos = sponsorBlock.resumeTarget(for: saved)
        sponsorBlock.rearm()
        // The source may already have built the stream at this position
        // (SABR opens at the playhead) — seeking to where playback already
        // stands is a no-op, so this stays unconditional.
        player.seek(
            to: CMTime(
                seconds: pos,
                preferredTimescale: 1_000
            ),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
        AppLog.player(
            "resumed at \(Int(pos))s of \(Int(dur))s"
                + (pos == saved ? "" : " (saved \(Int(saved))s is in a skipped segment)")
        )
    }

    func logPlaybackFailure(_ item: AVPlayerItem) {
        let nsError = item.error as NSError?
        let desc = item.error?.localizedDescription
            ?? "unknown"
        let domain = nsError?.domain ?? "nil"
        let code = nsError?.code ?? 0
        AppLog.player(
            "player item FAILED: \(desc)"
                + " domain=\(domain)"
                + " code=\(code)"
        )
        logUnderlyingError(nsError)
        // Whatever the domain, a failed item never plays again.
        hasSeenPlaybackError = true
        if !isRecoveringPlayback {
            AppLog.player(
                "player failure — scheduling recovery"
            )
            recoverPlayback()
        }
    }

    func logUnderlyingError(_ nsError: NSError?) {
        guard let underlying = nsError?
            .userInfo[NSUnderlyingErrorKey]
            as? NSError
        else {
            return
        }
        AppLog.player(
            "underlying error:"
                + " \(underlying.domain)"
                + " code=\(underlying.code)"
                + " \(underlying.localizedDescription)"
        )
    }

    @objc
    func playerItemDidFailToPlayToEnd(
        _ note: Notification
    ) {
        let errorKey =
            AVPlayerItemFailedToPlayToEndTimeErrorKey
        let error =
            (note.userInfo?[errorKey] as? Error)?
                .localizedDescription ?? "unknown"
        AppLog.player(
            "player item failed to end: \(error)"
        )
        hasSeenPlaybackError = true
        if !isRecoveringPlayback {
            recoverPlayback()
        }
    }

    @objc
    func playerItemNewErrorLogEntry(
        _ note: Notification
    ) {
        guard let item =
            note.object as? AVPlayerItem,
            let events = item.errorLog()?.events,
            let last = events.last
        else {
            AppLog.player(
                "player item new error log entry"
            )
            return
        }
        let domain = last.errorDomain
        let comment = last.errorComment ?? "nil"
        let uri = last.uri ?? "nil"
        AppLog.player(
            "player error log: domain=\(domain), code=\(last.errorStatusCode),"
                + " comment=\(comment), uri=\(uri)"
        )
        if last.errorStatusCode == 403 {
            // AVPlayer retries by itself, and the item fails if that does not
            // help. Only then is a rebuilt stream, or the last one, over.
            if playbackFacade.isRecoverySpent
                || (playbackFacade.recoveryAttempts > 0 && item.status != .readyToPlay) {
                return
            }
            hasSeenPlaybackError = true
            if !isRecoveringPlayback {
                AppLog.player(
                    "403 detected — scheduling recovery"
                )
                recoverPlayback()
            }
        }
    }

    /// Playback is over: nothing is left to try. The player view covers the
    /// label, in fullscreen from another window level, so both step aside.
    func showPlaybackError(_ message: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self else {
                return
            }
            (self.isRecoveringPlayback, self.isShowingPlaybackError) = (false, true)
            self.exitFullscreenIfNeeded()
            self.setErrorStatus(message)
            self.videoPlayerView?.hideBufferingIndicator()
            self.playerStatusLabel.isHidden = false
            self.playerContainer.bringSubviewToFront(self.playerStatusLabel)
        }
    }

    /// The error belongs on top of a player that stopped, and nowhere once it
    /// plays: AVPlayer can get past an error on its own. Leaving fullscreen
    /// puts the player view back on top, so this runs again after that.
    func raisePlaybackError() {
        // In the background the last video plays on while the next one loads,
        // and the error is the next one's.
        guard isShowingPlaybackError, savedPlayerForBackground == nil else {
            return
        }
        if videoPlayerView?.player?.timeControlStatus == .playing {
            (playerStatusLabel.isHidden, isShowingPlaybackError) = (true, false)
        } else {
            playerContainer.bringSubviewToFront(playerStatusLabel)
        }
    }

    /// A quality or track switch failed; the old item keeps playing.
    func showSwitchError(_ message: String) {
        DispatchQueue.main.async { [weak self] in
            self?.setErrorStatus(message)
        }
    }

    private func setErrorStatus(_ message: String) {
        playerSpinner.stopAnimating()
        playerStatusLabel.text = "player.error.withMessage".localized(with: message)
        playerStatusLabel.textColor = .systemRed
    }
}
