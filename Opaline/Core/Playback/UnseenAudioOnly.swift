import AVFoundation

/// Only the sound is fetched while nobody can see the video: the app is in
/// the background without PiP, or the PiP window is hidden at the screen
/// edge. Unlike `AudioOnlyMode` it never rebuilds the item. The generated
/// master lists an audio-only variant (`HLSGenerator.AudioOnlyVariant`), and
/// capping `preferredPeakBitRate` below every video variant makes AVPlayer
/// move onto it, keeping the audio rendition it already plays. Lifting the cap
/// lets it climb back to the video variant the same way.
enum UnseenAudioOnly {
    private(set) static var isActive = false

    /// Below any variant; AVPlayer then takes the lowest one, the audio-only.
    private static let cappedBitRate: Double = 1

    static func set(_ active: Bool, on item: AVPlayerItem?) {
        isActive = active
        item.map(apply)
    }

    /// Also applied to every new item, so a video that autoplays while the
    /// screen is away starts on the sound alone.
    static func apply(to item: AVPlayerItem) {
        item.preferredPeakBitRate = isActive ? cappedBitRate : 0
    }
}
