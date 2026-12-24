import Foundation

/// What the minting page runs. Each step answers through the `minter` message
/// handler with `{step, value}`, or `{step: "error", value}`.
enum OnDevicePoTokenScripts {
    static let handlerName = "minter"

    /// Runs YouTube's challenge program and answers with its response.
    static let runChallenge = """
    function (globalName, program) {
      var post = function (step, value) {
        window.webkit.messageHandlers.minter.postMessage({ step: step, value: String(value) });
      };
      try {
        window.minterOutput = [];
        window[globalName].a(program, function (snapshot) {
          snapshot(
            function (response) { post('response', response); },
            [undefined, undefined, window.minterOutput, undefined]
          );
        }, true, undefined, function () {}, [[], []]);
      } catch (error) { post('error', error); }
    }
    """

    /// Turns the integrity token into a po token bound to `identifier`.
    static let mint = """
    function (integrityToken, identifier) {
      var post = function (step, value) {
        window.webkit.messageHandlers.minter.postMessage({ step: step, value: String(value) });
      };
      var base64 = integrityToken.replace(/-/g, '+').replace(/_/g, '/').replace(/\\./g, '=');
      var binary = atob(base64);
      var bytes = new Uint8Array(binary.length);
      for (var i = 0; i < binary.length; i++) { bytes[i] = binary.charCodeAt(i); }
      Promise.resolve().then(function () {
        return window.minterOutput[0](bytes);
      }).then(function (mint) {
        return mint(new TextEncoder().encode(identifier));
      }).then(function (token) {
        var text = btoa(String.fromCharCode.apply(null, token));
        post('token', text.replace(/\\+/g, '-').replace(/\\//g, '_'));
      }).catch(function (error) { post('error', error); });
    }
    """

    /// A call of `function` with string arguments, safely quoted. The trailing
    /// `null` is the result: WebKit cannot hand a function or promise back.
    static func call(_ function: String, _ arguments: [String]) -> String? {
        guard let data = try? JSONSerialization.data(withJSONObject: arguments),
              let json = String(data: data, encoding: .utf8) else {
            return nil
        }
        return "(\(function)).apply(null, \(json)); null"
    }
}
