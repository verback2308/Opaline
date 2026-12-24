import Foundation

// MARK: - Direct Playback Response Parsing

extension InnertubeClient {
    static func parseDirectPlayback(
        json: [String: Any],
        videoId: String,
        client: PlaybackClient,
        onRefusal: (APIError) -> Void
    ) -> DirectPlaybackInfo? {
        guard let info = parseDirectPlaybackInfo(json) else {
            logDirectPlaybackError(
                json: json,
                videoId: videoId,
                client: client
            )
            if isAgeRestricted(json) {
                onRefusal(.ageRestricted)
            } else if isBotCheck(json) {
                // The flagged visitor identity is cached for 24h, so drop it
                // or every source keeps failing until it expires.
                InnertubeSession.invalidateVisitorIdentity()
                onRefusal(.botCheck)
            }
            return nil
        }
        let hlsFlag = info.hlsManifestURL != nil
        let progFlag = info.progressiveURL != nil
        let avFlag = info.videoURL != nil && info.audioURL != nil
        AppLog.innertube(
            "directPlayback selected (\(client)) \(videoId): "
                + "hls=\(hlsFlag) prog=\(progFlag) v+a=\(avFlag)"
        )
        return info
    }

    /// The age gate answers `LOGIN_REQUIRED` just like the bot check does, but
    /// it is about the video: a fresh visitor identity gets the same answer.
    static func isAgeRestricted(_ json: [String: Any]) -> Bool {
        let playability = json["playabilityStatus"] as? [String: Any]
        let status = playability?["status"] as? String
        return playability?["desktopLegacyAgeGateReason"] != nil
            || status == "AGE_VERIFICATION_REQUIRED"
            || status == "AGE_CHECK_REQUIRED"
    }

    /// `LOGIN_REQUIRED` without an age gate is YouTube's bot check, not a real
    /// sign-in problem.
    static func isBotCheck(_ json: [String: Any]) -> Bool {
        let status = (json["playabilityStatus"]
            as? [String: Any])?["status"] as? String
        return status == "LOGIN_REQUIRED"
    }

    static func logDirectPlaybackError(
        json: [String: Any],
        videoId: String,
        client: PlaybackClient
    ) {
        if let errorObj = json["error"],
           let data = try? JSONSerialization.data(
               withJSONObject: errorObj,
               options: .prettyPrinted
           ),
           let str = String(data: data, encoding: .utf8) {
            AppLog.innertube(
                "directPlayback error (\(client.name)): \(str)"
            )
        }
        logPlayerDebug(
            videoId: videoId,
            contextName: client.name,
            json: json
        )
    }
}
