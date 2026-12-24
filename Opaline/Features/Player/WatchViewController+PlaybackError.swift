import AVFoundation
import UIKit

// MARK: - Telling the user why playback failed

extension WatchViewController {
    /// The rebuild failed, but the old item still has a buffer to play.
    private var isPlayingOn: Bool {
        guard savedPlayerForBackground == nil, let player = videoPlayerView?.player else {
            return false
        }
        return player.timeControlStatus == .playing && player.currentItem?.status != .failed
    }

    /// Playback is over: nothing is left to try. The player view covers the
    /// label, in fullscreen from another window level, so both step aside.
    func showPlaybackError(_ message: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self else {
                return
            }
            self.isRecoveringPlayback = false
            if self.isPlayingOn {
                self.pendingRecoverySeek = false
                self.showPlaybackErrorOnceStalled(message)
                return
            }
            self.isShowingPlaybackError = true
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
        guard isShowingPlaybackError else {
            return
        }
        guard videoPlayerView?.player?.timeControlStatus == .playing else {
            playerContainer.bringSubviewToFront(playerStatusLabel)
            return
        }
        // In the background the last video plays on while the next one loads,
        // and the error is the next one's.
        guard savedPlayerForBackground == nil else {
            return
        }
        (playerStatusLabel.isHidden, isShowingPlaybackError) = (true, false)
        if let playerView = videoPlayerView {
            playerContainer.bringSubviewToFront(playerView)
        }
    }

    /// Shows the error if the current item runs dry within the next minute.
    /// AVPlayer may get past the trouble by itself, and does not always fail
    /// an item it cannot feed.
    func showPlaybackErrorOnceStalled(_ message: String) {
        guard let item = videoPlayerView?.player?.currentItem else {
            return
        }
        checkForStall(of: item, message: message, checksLeft: 30, wasWaiting: false)
    }

    private func checkForStall(
        of item: AVPlayerItem, message: String, checksLeft: Int, wasWaiting: Bool
    ) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self, weak item] in
            guard let self, let item, checksLeft > 0,
                  let player = self.videoPlayerView?.player, player.currentItem === item,
                  !self.isRecoveringPlayback, !self.isShowingPlaybackError else {
                return
            }
            let isWaiting = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
            if isWaiting, wasWaiting {
                self.showPlaybackError(message)
                return
            }
            self.checkForStall(
                of: item, message: message, checksLeft: checksLeft - 1, wasWaiting: isWaiting
            )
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
