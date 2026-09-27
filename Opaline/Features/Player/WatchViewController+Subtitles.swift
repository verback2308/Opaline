import UIKit

// MARK: - Subtitle Handling

extension WatchViewController {
    /// The track being shown, or the first one when subtitles are off:
    /// timedtext translates from whichever track the request names.
    private var translationSource: SubtitleTrack? {
        captionTracks.first { $0.languageCode == activeSubtitleLanguage }
            ?? captionTracks.first
    }

    func showSubtitlePicker() {
        var items: [PlayerMenuItem] = []
        if activeSubtitleLanguage != nil {
            items.append(
                PlayerMenuItem(
                    title: "player.subtitles.off".localized,
                    isDestructive: true
                ) { [weak self] in
                    self?.deactivateSubtitles()
                }
            )
        }
        for track in captionTracks {
            let suffix = track.isAsr
                ? "player.subtitles.autoSuffix".localized : ""
            items.append(
                PlayerMenuItem(title: track.name + suffix) { [weak self] in
                    self?.activateSubtitle(track: track)
                }
            )
        }
        if let source = translationSource, !source.translationLanguages.isEmpty {
            let title = "player.subtitles.translate".localized
            items.append(PlayerMenuItem(title: title) { [weak self] in
                self?.showTranslationPicker(for: source)
            })
        }
        presentPlayerMenu(
            title: "player.menu.subtitles".localized, items: items
        )
    }

    private func showTranslationPicker(for source: SubtitleTrack) {
        let items = source.translationLanguages.map { language in
            PlayerMenuItem(title: language.name) { [weak self] in
                var track = source
                track.translationLanguage = language.code
                self?.activateSubtitle(track: track)
            }
        }
        presentPlayerMenu(
            title: "player.subtitles.translate".localized, items: items
        )
    }

    func activateSubtitle(track: SubtitleTrack) {
        activeSubtitleLanguage = track.languageCode
        videoPlayerView?.setCaptionTracks(
            captionTracks,
            activeLanguage: track.languageCode
        )
        SubtitleService.shared.load(
            track: track
        ) { [weak self] cues in
            self?.videoPlayerView?.setSubtitleCues(cues)
        }
    }

    func deactivateSubtitles() {
        activeSubtitleLanguage = nil
        videoPlayerView?.clearSubtitles()
        videoPlayerView?.setCaptionTracks(
            captionTracks,
            activeLanguage: nil
        )
    }
}
