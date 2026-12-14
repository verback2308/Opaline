import UIKit

// MARK: - Audio-only while the video is unseen, and network-driven quality
//
// In the background (no PiP) or with PiP hidden at the screen edge, only the
// sound is fetched, by capping the item's bitrate to its audio-only variant
// (`UnseenAudioOnly`), so the audio never stops. A network change swaps the
// item on the running player instead.

extension WatchViewController {
    /// Playing on in the background, the player would keep fetching video
    /// segments nobody sees. Switch to audio-only instead, unless the video is
    /// on screen in PiP. Auto-PiP starts asynchronously, so its state is read
    /// a moment later rather than right away.
    func scheduleBackgroundAudioOnly() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self,
                  UIApplication.shared.applicationState == .background,
                  self.videoPlayerView?.isPiPActive != true
            else { return }
            self.enterAudioOnlyUnseen(reason: "background")
        }
    }

    /// PiP hidden at the screen edge (suspended): nobody sees the video, so
    /// only the sound is fetched until the window comes back.
    func pipSuspensionChanged(_ suspended: Bool) {
        if suspended {
            enterAudioOnlyUnseen(reason: "PiP suspended")
        } else if UIApplication.shared.applicationState == .background {
            restoreVideoAfterBackground()
        }
    }

    /// Audio-only while the video is not visible, undone by
    /// `restoreVideoAfterBackground`. Only for a playing video whose source
    /// offers audio-only, and never over a mode the user picked.
    private func enterAudioOnlyUnseen(reason: String) {
        guard (videoPlayerView?.player?.rate ?? 0) > 0,
              !AudioOnlyMode.isEnabled,
              let source = playbackFacade.activeVideoSource,
              source.availableQualities.contains(where: {
                  $0.id == AudioOnlyMode.qualityID
              })
        else { return }
        AppLog.player("\(reason): capping to the audio-only variant")
        UnseenAudioOnly.set(true, on: videoPlayerView?.player?.currentItem)
    }

    /// Undoes `enterAudioOnlyUnseen`: AVPlayer climbs back to the video
    /// variant while the sound keeps playing.
    func restoreVideoAfterBackground() {
        guard UnseenAudioOnly.isActive else {
            return
        }
        AppLog.player("video visible again: lifting the audio-only cap")
        UnseenAudioOnly.set(false, on: videoPlayerView?.player?.currentItem)
    }

    /// A normal quality switch builds a new AVPlayer, pausing the old one
    /// first. iOS will not start a new player in the background, so playback
    /// would stop there. Swapping only the item on the player that is already
    /// running keeps the sound going, and the old item plays until the new
    /// one is ready.
    private func switchQualityKeepingPlayer(
        _ quality: VideoQuality, source: VideoSource
    ) {
        savedPlayerForBackground = videoPlayerView?.player
        selectSourceQuality(quality, source: source)
    }

    /// Wi-Fi came or went mid-video: move to the tier the setting for the new
    /// network allows (Settings → Quality), keeping the player running.
    /// Audio-only is left alone, whoever turned it on.
    @objc
    func networkTypeDidChange() {
        guard !AudioOnlyMode.isEnabled,
              let source = playbackFacade.activeVideoSource,
              let current = source.currentQuality,
              current.height != nil
        else { return }
        let cap = VideoQualityStore.maxHeight ?? Int.max
        let target = source.availableQualities
            .filter { ($0.height ?? 0) > 0 && ($0.height ?? 0) <= cap }
            .max { ($0.height ?? 0, $0.fps ?? 0) < ($1.height ?? 0, $1.fps ?? 0) }
        guard let target, target.id != current.id else {
            return
        }
        AppLog.player(
            "network changed (cellular=\(NetworkType.isCellular)):"
                + " \(current.label) -> \(target.label)"
        )
        switchQualityKeepingPlayer(target, source: source)
    }
}
