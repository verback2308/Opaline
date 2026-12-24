/// Why a token could not be minted on the device.
enum MintError: Error {
    case badChallenge
    case badIntegrityToken
    case leftApp
    case network(status: Int)
    case slowNetwork
    case script(String)
    case timedOut
    case unavailable

    /// The rest pass on their own, so the next video may well get its token.
    var isDeviceFault: Bool {
        switch self {
        case .script, .timedOut:
            return true
        default:
            return false
        }
    }
}
