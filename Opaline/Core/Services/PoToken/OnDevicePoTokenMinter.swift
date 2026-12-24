import WebKit

/// Mints a television's proof-of-origin token in the device's own WebKit.
///
/// YouTube tells a real browser engine from an imitated one, and issues the
/// imitation a weaker token: longer (128 characters rather than 120–124), and
/// good for no more than the first minute of a video. A server without a
/// browser gets the weaker kind, so the television's token is made here.
///
/// One mint is one instance and one throwaway web view. Main thread only.
final class OnDevicePoTokenMinter: NSObject {
    /// When a web view that has not answered never will. Minting takes about
    /// two seconds on an A9X, and longer on what came before it.
    private static let timeout: TimeInterval = 20
    /// A device that keeps failing would pay the timeout on every video.
    private static let failuresBeforeRest = 2
    /// Grows with every failure after that, until a mint succeeds.
    private static let rest: TimeInterval = 10 * 60
    /// After a failure that passes on its own.
    private static let pause: TimeInterval = 60
    private static var isMinting = false
    private static var failuresInARow = 0
    private static var restsUntil = Date.distantPast

    /// iOS suspends web content while the app is in the background, even when
    /// audio keeps the app itself running.
    private static var isAvailable: Bool {
        !isMinting && Date() >= restsUntil
            && UIApplication.shared.applicationState != .background
    }

    private let identifier: String
    private let transport: HTTPTransport
    private let started = Date()
    private var completion: ((Result<String, Error>) -> Void)?
    private var webView: WKWebView?
    private var challenge: TVChallenge?
    private var interpreter = ""
    /// Time spent on requests, which says nothing about the device.
    private var networkTime: TimeInterval = 0
    private var loadingSince: Date?
    /// Keeps the instance alive while its web view works.
    private var selfWhileMinting: OnDevicePoTokenMinter?

    private init(
        identifier: String,
        transport: HTTPTransport,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        self.identifier = identifier
        self.transport = transport
        self.completion = completion
        super.init()
    }

    /// Answers on the main thread, exactly once.
    static func mint(
        identifier: String,
        transport: HTTPTransport,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        DispatchQueue.main.async {
            guard isAvailable else {
                completion(.failure(MintError.unavailable))
                return
            }
            OnDevicePoTokenMinter(
                identifier: identifier, transport: transport, completion: completion
            ).start()
        }
    }

    private static func note(success: Bool) {
        failuresInARow = success ? 0 : failuresInARow + 1
        if failuresInARow >= failuresBeforeRest {
            let rests = Double(failuresInARow - failuresBeforeRest + 1)
            restsUntil = Date().addingTimeInterval(rest * rests)
        }
    }

    private func start() {
        selfWhileMinting = self
        Self.isMinting = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.timeout) { [weak self] in
            self?.timeOut()
        }
        load(AppURLs.TVAttestation.config, userAgent: UserAgent.webOSTV) { minter, data in
            guard let config = String(bytes: data, encoding: .utf8),
                  let challenge = TVChallenge(config: config) else {
                minter.finish(.failure(MintError.badChallenge))
                return
            }
            minter.challenge = challenge
            minter.loadInterpreter(of: challenge)
        }
    }

    private func timeOut() {
        let current = loadingSince.map { Date().timeIntervalSince($0) } ?? 0
        let isSlowNetwork = networkTime + current > Self.timeout / 2
        finish(.failure(isSlowNetwork ? MintError.slowNetwork : MintError.timedOut))
    }

    /// The page is suspended from here on, so there is no answer to wait for.
    @objc
    private func appDidEnterBackground() {
        finish(.failure(MintError.leftApp))
    }

    private func loadInterpreter(of challenge: TVChallenge) {
        if let script = challenge.interpreterScript {
            openPage(with: script)
            return
        }
        load(challenge.interpreterURL) { minter, data in
            guard let script = String(bytes: data, encoding: .utf8) else {
                minter.finish(.failure(MintError.badChallenge))
                return
            }
            minter.openPage(with: script)
        }
    }

    private func openPage(with script: String) {
        interpreter = script
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.add(
            self, name: OnDevicePoTokenScripts.handlerName
        )
        let view = WKWebView(frame: UIScreen.main.bounds, configuration: configuration)
        view.navigationDelegate = self
        webView = view
        view.loadHTMLString(
            "<!DOCTYPE html><html><head></head><body></body></html>",
            baseURL: URL(string: AppURLs.YouTube.base)
        )
    }

    private func requestIntegrityToken(for response: String, userAgent: String) {
        guard let challenge else {
            return
        }
        let headers = [
            HTTPHeader.contentType: "application/json+protobuf",
            "x-goog-api-key": YouTubeCredentials.tvApiKey,
            "x-user-agent": "grpc-web-javascript/0.1"
        ]
        load(
            AppURLs.TVAttestation.integrityToken,
            userAgent: userAgent,
            headers: headers,
            body: try? JSONSerialization.data(withJSONObject: [challenge.requestKey, response])
        ) { minter, data in
            let answer = (try? JSONSerialization.jsonObject(with: data)) as? [Any]
            guard let token = answer?.first as? String else {
                minter.finish(.failure(MintError.badIntegrityToken))
                return
            }
            minter.run(OnDevicePoTokenScripts.mint, [token, minter.identifier])
        }
    }

    private func run(_ function: String, _ arguments: [String]) {
        guard let script = OnDevicePoTokenScripts.call(function, arguments) else {
            return
        }
        webView?.evaluateJavaScript(script) { [weak self] _, error in
            if let error {
                self?.finish(.failure(MintError.script(error.localizedDescription)))
            }
        }
    }

    private func finish(_ result: Result<String, Error>) {
        guard let completion else {
            return
        }
        self.completion = nil
        Self.isMinting = false
        webView?.navigationDelegate = nil
        webView?.configuration.userContentController.removeScriptMessageHandler(
            forName: OnDevicePoTokenScripts.handlerName
        )
        webView = nil
        let ms = Int(Date().timeIntervalSince(started) * 1_000)
        switch result {
        case .success:
            Self.note(success: true)
            AppLog.poToken("minted on device in \(ms)ms")
        case .failure(let error):
            if (error as? MintError)?.isDeviceFault == true {
                Self.note(success: false)
            } else if UIApplication.shared.applicationState != .background {
                Self.restsUntil = Date().addingTimeInterval(Self.pause)
            }
            AppLog.poToken("on-device mint failed after \(ms)ms: \(error)")
        }
        completion(result)
        selfWhileMinting = nil
    }
}

// MARK: - Requests

extension OnDevicePoTokenMinter {
    /// Cookieless: the token must not tie the television to another session.
    private func load(
        _ url: URL?,
        userAgent: String? = nil,
        headers: [String: String] = [:],
        body: Data? = nil,
        then next: @escaping (OnDevicePoTokenMinter, Data) -> Void
    ) {
        guard let url else {
            finish(.failure(MintError.badChallenge))
            return
        }
        var request = HTTPRequest(
            method: body == nil ? .get : .post, url: url, headers: headers, body: body
        )
        request.headers[HTTPHeader.userAgent] = userAgent
        request.timeout = Self.timeout
        request.sendsCookies = false
        request.isPlayback = true
        let begun = Date()
        loadingSince = begun
        transport.send(request, cancellationToken: nil) { [weak self] result in
            DispatchQueue.main.async {
                guard let self, self.completion != nil else {
                    return
                }
                self.networkTime += Date().timeIntervalSince(begun)
                self.loadingSince = nil
                switch result {
                case .success(let response) where !(200..<300).contains(response.status):
                    self.finish(.failure(MintError.network(status: response.status)))
                case .success(let response):
                    next(self, response.data)
                case .failure(let error):
                    self.finish(.failure(error))
                }
            }
        }
    }
}

// MARK: - The page

extension OnDevicePoTokenMinter: WKNavigationDelegate, WKScriptMessageHandler {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
        webView.evaluateJavaScript(interpreter + "\n;null") { [weak self] _, error in
            guard let self, let challenge = self.challenge else {
                return
            }
            if let error {
                self.finish(.failure(MintError.script(error.localizedDescription)))
                return
            }
            self.run(
                OnDevicePoTokenScripts.runChallenge,
                [challenge.globalName, challenge.program]
            )
        }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        finish(.failure(MintError.script("web content process terminated")))
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        let body = message.body as? [String: String]
        let value = body?["value"] ?? ""
        switch body?["step"] {
        case "response":
            // The integrity token is issued to the engine that ran the
            // challenge, so the request has to name that same engine.
            webView?.evaluateJavaScript("navigator.userAgent") { [weak self] agent, _ in
                self?.requestIntegrityToken(for: value, userAgent: agent as? String ?? "")
            }
        case "token":
            finish(value.isEmpty ? .failure(MintError.script("empty token")) : .success(value))
        default:
            finish(.failure(MintError.script(value)))
        }
    }
}
