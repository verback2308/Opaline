import Foundation

// MARK: - Playback / streaming-data models
//
// Parsed from /player responses (InnertubeClientPlayerParsing). Split from
// Video.swift purely by domain: these are streaming formats, not tiles.

struct DashFormatInfo {
    /// Stands in for a format the server described but handed no URL for —
    /// the TV client does this for everything, because it is SABR-only. SABR
    /// addresses formats by id, so the URL is never read on that path; keeping
    /// it non-optional avoids threading an optional through the byte-range
    /// machinery that always has one.
    static let noDirectURL = URL(fileURLWithPath: "/sabr-only")

    let url: URL
    /// False when the response carried no URL for this format (see
    /// [[noDirectURL]]) — such a format can only be played over SABR.
    var hasDirectURL: Bool { url != Self.noDirectURL }

    let itag: Int
    let mimeType: String       // e.g. "video/mp4; codecs=\"avc1.4d401f\""
    let codecs: String         // e.g. "avc1.4d401f"
    let bitrate: Int
    let contentLength: Int64
    let initRangeEnd: Int      // e.g. 739
    let indexRangeStart: Int   // e.g. 740
    let indexRangeEnd: Int     // e.g. 11739
    let width: Int?
    let height: Int?
    let fps: Int?
    /// YouTube's own tier name ("1080p", "1080p60"). Preferred over deriving
    /// from `height` — non-16:9 videos have off-ladder heights (1920x1012 is
    /// still the "1080p" tier, not "1012p").
    let qualityLabel: String?
    /// Ciphered `s` challenge when the format arrived as a `signatureCipher`
    /// (mweb; kids content) — `url` 403s until the solved value is appended
    /// as the `sigParam` query parameter.
    let sigChallenge: String?
    /// Query-param name for the solved signature (`sp` from the cipher).
    let sigParam: String?
    /// The rendition's true length, as the server states it. AVFoundation
    /// reads twice that off these fragmented MP4s once they are on disk, so
    /// the download trusts this number over the file's own timeline.
    let approxDurationMs: Int?
    /// When this rendition was encoded. SABR addresses a format by itag *and*
    /// this value, so it has to survive into the request.
    let lastModified: String?
    /// `audioTrack` metadata on dubbed audio formats — nil on video formats
    /// and on videos without dubs. `audioTrackId` is YouTube's track id
    /// ("ru.3"), `audioTrackName` its localized display name ("Russian").
    /// `audioIsDefault` follows the request's `hl`, NOT the upload language.
    let audioTrackId: String?
    let audioTrackName: String?
    let audioIsDefault: Bool
    /// `xtags` — the track's encoded attributes (`acont`, `lang`). SABR needs
    /// it in `FormatId` or the server serves no media at all: verified
    /// 2026-08-14, a request carrying only the itag is answered with policy
    /// and zero `MEDIA` parts whenever the format has xtags.
    let xtags: String?

    /// The upload-language track — id suffix ".4" (`acont=original`).
    var audioIsOriginal: Bool { audioTrackId?.hasSuffix(".4") == true }
}

struct DirectPlaybackInfo {
    let hlsManifestURL: URL?
    let dashManifestURL: URL?
    let progressiveURL: URL?
    let videoURL: URL?
    let audioURL: URL?
    let serverAbrStreamingURL: URL?
    let videoPlaybackUstreamerConfig: String?
    let onesieUstreamerConfig: String?
    let sabrVideoFormat: SabrFormatInfo?
    let sabrAudioFormat: SabrFormatInfo?
    let videoItag: Int?
    let audioItag: Int?
    let qualityLabel: String?
    let visitorData: String?
    let hasPlaybackUstreamerConfig: Bool
    let dashVideoFormat: DashFormatInfo?
    let dashAudioFormat: DashFormatInfo?
    let allDashVideoFormats: [DashFormatInfo]
    /// Best audio/mp4 format per distinct audio track (dub) — one entry per
    /// language, original track first. Empty when the video has no track
    /// metadata (single-audio videos still populate `dashAudioFormat`).
    let allDashAudioFormats: [DashFormatInfo]
    let duration: Double?
    let playbackTrackingURLs: WatchtimeURLs?
    let captionTracks: [SubtitleTrack]
    let storyboard: Storyboard?
}

/// Distinct audio-track (dub) metadata from a /player response — the listing
/// only, no playable formats attached.
struct AudioTrackInfo {
    let id: String
    let displayName: String
    let isDefault: Bool
}

struct WatchtimeURLs {
    let playbackURL: String
    let watchtimeURL: String
    let duration: Double?
}

struct SabrFormatInfo {
    let itag: Int
    let lastModified: String?
    let xtags: String?
    let audioTrackId: String?
    let isDrc: Bool
    let mimeType: String?
    let bitrate: Int?
    let width: Int?
    let height: Int?
}
