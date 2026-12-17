import Foundation

struct SubtitleTrack: Codable {
    struct Language {
        let code: String
        let name: String
    }

    private enum CodingKeys: CodingKey {
        case name
        case languageCode
        case url
        case isAsr
    }

    let name: String
    let languageCode: String
    let url: URL
    var isAsr: Bool = false
    /// `tlang` asked of timedtext: the server translates the track itself.
    var translationLanguage: String?
    /// What timedtext can translate this track into. Not saved with a
    /// download: a stored track plays offline, where nothing translates.
    var translationLanguages: [Language] = []
}
