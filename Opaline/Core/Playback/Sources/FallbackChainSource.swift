import Foundation

/// Plays a video by walking the user's chain of steps: the first step that
/// loads wins, and a failure moves to the next one.
///
/// Quality and audio-track questions are delegated to whichever step is
/// playing, so the player shell keeps talking to a single `VideoSource` and
/// never learns that there is a chain at all.
final class FallbackChainSource: VideoSource {
    private static let exhaustedError = NSError(
        domain: "FallbackChainSource",
        code: 0,
        userInfo: [NSLocalizedDescriptionKey: "No playback source could serve this video"]
    )

    private let steps: [PlaybackStep]
    private let apiClient: WatchService
    /// Sources already built, by step id — a step is built once per video and
    /// reused if the chain comes back to it.
    private var built: [String: VideoSource] = [:]
    /// The step answering playback and quality questions right now.
    private(set) var active: VideoSource?
    private(set) var activeIndex = 0
    /// Visitor identities burned on this video so far. The facade hands its
    /// count in and reads it back, so both retries share one budget.
    private(set) var identityRedraws: Int
    /// YouTube asked for a confirmed age, so only signed-in steps can play it.
    private(set) var isAgeRestricted = false
    /// A signed-in step got further than the age gate, so whatever ended
    /// playback after that, it was not YouTube refusing the video.
    private var didSignInPassAgeGate = false

    var name: String { active?.name ?? steps.first?.id ?? "chain" }
    var listsAudioTracks: Bool { dubCapableSource() != nil }
    var supportsQualitySelection: Bool { active?.supportsQualitySelection ?? false }
    var availableQualities: [VideoQuality] { active?.availableQualities ?? [] }
    var currentQuality: VideoQuality? { active?.currentQuality }
    var currentCodecs: String? { active?.currentCodecs }
    var availableAudioTracks: [AudioTrack] { active?.availableAudioTracks ?? [] }
    var currentAudioTrack: AudioTrack? { active?.currentAudioTrack }

    init(steps: [PlaybackStep], apiClient: WatchService, identityRedraws: Int = 0) {
        self.steps = steps
        self.apiClient = apiClient
        self.identityRedraws = identityRedraws
    }

    func loadPlayback(
        videoId: String,
        cancellation: CancellationToken?,
        completion: @escaping (Result<PreparedPlayback, Error>) -> Void
    ) {
        attempt(
            from: 0, videoId: videoId, cancellation: cancellation, completion: completion
        )
    }

    /// Rebuilds on the next step after the current one — what a mid-playback
    /// failure needs, since the step that died will die again.
    func advance(
        videoId: String,
        cancellation: CancellationToken?,
        completion: @escaping (Result<PreparedPlayback, Error>) -> Void
    ) {
        attempt(
            from: activeIndex + 1,
            videoId: videoId,
            cancellation: cancellation,
            completion: completion
        )
    }

    func selectQuality(
        _ quality: VideoQuality,
        resumeAt: Double?,
        completion: @escaping (Result<PreparedPlayback, Error>) -> Void
    ) {
        guard let active else {
            completion(.failure(Self.exhaustedError))
            return
        }
        active.selectQuality(quality, resumeAt: resumeAt, completion: completion)
    }

    func selectAudioTrack(
        _ track: AudioTrack,
        resumeAt: Double?,
        completion: @escaping (Result<PreparedPlayback, Error>) -> Void
    ) {
        guard let active else {
            completion(.failure(Self.exhaustedError))
            return
        }
        active.selectAudioTrack(track, resumeAt: resumeAt, completion: completion)
    }

    func probeAudioTracks(
        videoId: String,
        completion: @escaping ([AudioTrack]) -> Void
    ) {
        guard let source = dubCapableSource() else {
            completion([])
            return
        }
        source.probeAudioTracks(videoId: videoId, completion: completion)
    }

    /// Asked of the step that would play, without playing it: the answer is
    /// the ladder the network offers, which is all a downloaded video needs
    /// to show alongside its saved copy.
    func probeQualities(
        videoId: String,
        completion: @escaping ([VideoQuality]) -> Void
    ) {
        guard let step = steps.first else {
            completion([])
            return
        }
        source(for: step).probeQualities(videoId: videoId, completion: completion)
    }

    func releaseResources() {
        built.values.forEach { $0.releaseResources() }
        built.removeAll()
        active = nil
    }

    /// The first step in the chain that can list dubs. Asked by capability,
    /// not by sign-in: visionOS lists and plays them anonymously, so an
    /// account is no longer what dubbed audio depends on.
    func dubCapableSource() -> VideoSource? {
        for step in steps {
            let candidate = source(for: step)
            if candidate.listsAudioTracks {
                return candidate
            }
        }
        return nil
    }

    private func attempt(
        from index: Int,
        videoId: String,
        cancellation: CancellationToken?,
        completion: @escaping (Result<PreparedPlayback, Error>) -> Void
    ) {
        guard let index = nextIndex(from: index) else {
            completion(.failure(
                isAgeRestricted && !didSignInPassAgeGate
                    ? APIError.ageRestricted : Self.exhaustedError
            ))
            return
        }
        guard cancellation?.isCancelled != true else {
            return
        }
        let step = steps[index]
        let source = source(for: step)
        active = source
        activeIndex = index
        if index > 0 {
            PlaybackProgress.step("player.status.tryingFallback")
        }
        let generation = InnertubeSession.identityGeneration
        source.loadPlayback(videoId: videoId, cancellation: cancellation) { [weak self] result in
            self?.stepFinished(
                result,
                step: step,
                index: index,
                generation: generation,
                videoId: videoId,
                cancellation: cancellation,
                completion: completion
            )
        }
    }

    /// Anonymous steps all get the same refusal for an age-restricted video.
    private func nextIndex(from index: Int) -> Int? {
        steps.indices.first {
            $0 >= index && (!isAgeRestricted || steps[$0].requiresSignIn)
        }
    }

    /// The step failed because googlevideo throttles the visitor identity it
    /// ran under: the same step on a fresh one usually plays. Moving on instead
    /// lands on SABR, which starts under a throttled identity just as happily
    /// and dies a minute in.
    ///
    /// A bot check drops the identity too, but has a retry of its own in the
    /// facade, and the next step may well pass it.
    ///
    /// Returns true when the step should run again.
    private func redrawIdentity(
        after error: Error, since generation: Int
    ) -> Bool {
        guard InnertubeSession.identityGeneration != generation,
              identityRedraws < PlaybackFacade.maxIdentityRedraws else {
            return false
        }
        if case .botCheck? = error as? APIError {
            return false
        }
        identityRedraws += 1
        let count = "\(identityRedraws)/\(PlaybackFacade.maxIdentityRedraws)"
        AppLog.player("chain: identity redraw \(count)")
        PlaybackProgress.step("player.status.identityRedraw", count)
        return true
    }

    // swiftlint:disable:next function_parameter_count
    private func stepFinished(
        _ result: Result<PreparedPlayback, Error>,
        step: PlaybackStep,
        index: Int,
        generation: Int,
        videoId: String,
        cancellation: CancellationToken?,
        completion: @escaping (Result<PreparedPlayback, Error>) -> Void
    ) {
        if case .failure(APIError.ageRestricted) = result {
            isAgeRestricted = true
        } else if step.requiresSignIn {
            didSignInPassAgeGate = true
        }
        guard case .failure(let error) = result else {
            completion(result)
            return
        }
        AppLog.player("chain: \(step.id) failed (\(error.localizedDescription))")
        let redraws = redrawIdentity(after: error, since: generation)
        DispatchQueue.main.asyncAfter(
            deadline: .now() + (redraws ? PlaybackFacade.identityRedrawDelay : 0)
        ) { [weak self] in
            self?.attempt(
                from: redraws ? index : index + 1,
                videoId: videoId,
                cancellation: cancellation,
                completion: completion
            )
        }
    }

    private func source(for step: PlaybackStep) -> VideoSource {
        if let existing = built[step.id] {
            return existing
        }
        let source = step.make(apiClient)
        built[step.id] = source
        return source
    }
}
