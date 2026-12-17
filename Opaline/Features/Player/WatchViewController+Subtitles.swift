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
        items += subtitleOptions()
        for track in captionTracks {
            let suffix = track.isAsr
                ? "player.subtitles.autoSuffix".localized : ""
            items.append(
                PlayerMenuItem(title: track.name + suffix) { [weak self] in
                    self?.activateSubtitle(track: track)
                }
            )
        }
        presentPlayerMenu(
            title: "player.menu.subtitles".localized,
            items: items
        )
    }

    /// Translation and text size. Above the tracks: a video can carry dozens.
    private func subtitleOptions() -> [PlayerMenuItem] {
        var items: [PlayerMenuItem] = []
        if let source = translationSource, !source.translationLanguages.isEmpty {
            let title = "player.subtitles.translate".localized
            items.append(PlayerMenuItem(title: title) { [weak self] in
                self?.showTranslationPicker(for: source)
            })
        }
        items.append(PlayerMenuItem(
            title: "settings.row.subtitleSize".localized
        ) { [weak self] in
            self?.showSubtitleSizePicker()
        })
        return items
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

    /// Changes this video only; Settings holds the default.
    private func showSubtitleSizePicker() {
        let current = videoPlayerView?.subtitleSize
        let items = SubtitleSize.allCases.map { size in
            PlayerMenuItem(
                title: size == current ? "✓ \(size.displayName)" : size.displayName
            ) { [weak self] in
                self?.videoPlayerView?.setSubtitleSize(size)
            }
        }
        presentPlayerMenu(
            title: "settings.row.subtitleSize".localized, items: items
        )
    }

    func activateSubtitle(track: SubtitleTrack) {
        activeSubtitleLanguage = track.languageCode
        videoPlayerView?.setCaptionTracks(
            captionTracks,
            activeLanguage: track.languageCode
        )
        let token = pageLoadToken
        SubtitleService.shared.load(
            track: track
        ) { [weak self] cues in
            guard !token.isCancelled else {
                return
            }
            guard cues.isEmpty, track.translationLanguage != nil else {
                self?.videoPlayerView?.setSubtitleCues(cues)
                return
            }
            self?.translationFailed()
        }
    }

    /// YouTube often refuses to translate. The subtitles already on screen
    /// stay; without any, the CC button must not claim there are some.
    private func translationFailed() {
        guard let playerView = videoPlayerView else {
            return
        }
        if playerView.subtitleCues.isEmpty {
            deactivateSubtitles()
        }
        ToastView.show(
            "player.subtitles.translateFailed".localized,
            in: playerView,
            isError: true
        )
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
