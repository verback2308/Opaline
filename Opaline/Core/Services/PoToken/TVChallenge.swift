import Foundation

/// The attestation challenge `youtube.com/tv` hands its own client.
struct TVChallenge {
    /// Names the client the integrity token is issued to.
    let requestKey: String
    let program: String
    let globalName: String
    /// The interpreter the program runs on: inline, or where to load it.
    let interpreterScript: String?
    let interpreterURL: URL?

    /// Reads the TV app's config, where the challenge is JSON inside a string.
    init?(config: String) {
        guard let key = Self.capture(#""challengeRequestKey":"(.*?)""#, in: config),
              let escaped = Self.capture(
                  #""challengeParams":\{"R":"(.*?[^\\])","T""#, in: config
              ),
              let wrapper = Self.object(from: "{\"value\":\"\(escaped)\"}"),
              let params = (wrapper["value"] as? String).flatMap(Self.object(from:)),
              let challenge = params["bgChallenge"] as? [String: Any],
              let program = challenge["program"] as? String,
              let globalName = challenge["globalName"] as? String else {
            return nil
        }
        let script = (challenge["interpreterJavascript"] as? [String: Any])?
            .values.compactMap { $0 as? String }.first
        let address = (challenge["interpreterUrl"] as? [String: Any])?
            .values.compactMap { $0 as? String }.first
        requestKey = key
        self.program = program
        self.globalName = globalName
        interpreterScript = script
        interpreterURL = address.flatMap {
            URL(string: $0.hasPrefix("//") ? "https:" + $0 : $0)
        }
        if interpreterScript == nil, interpreterURL == nil {
            return nil
        }
    }

    private static func capture(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(
            pattern: pattern, options: .dotMatchesLineSeparators
        ), let match = regex.firstMatch(
            in: text, range: NSRange(text.startIndex..., in: text)
        ), let range = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[range])
    }

    private static func object(from json: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
    }
}
