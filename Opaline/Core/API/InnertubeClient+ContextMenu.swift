import Foundation

// MARK: - Context menu
//
// Since late September 2026 the TV home feed no longer sends a tile's menu,
// channel link or avatar with the tile. All it carries is a long-press
// command naming the `PAcontext_menu` panel, and the menu — "Go to channel",
// "Not interested", "Don't recommend channel" — comes from `get_panel`
// (device-checked 2026-09-27, #135).

/// What a Home card's menu panel offers that the tile itself no longer does.
struct ContextMenu {
    static let panelId = "PAcontext_menu"

    let channelId: String?
    let feedbackActions: [FeedbackAction]
}

extension InnertubeClient {
    func fetchContextMenu(
        params: String,
        completion: @escaping (Result<ContextMenu, Error>) -> Void
    ) {
        OAuthClient.shared.validToken { [weak self] result in
            switch result {
            case .failure(let error):
                completion(.failure(error))
            case .success(let token):
                self?.executeGetPanel(params: params, token: token, completion: completion)
            }
        }
    }

    private func executeGetPanel(
        params: String,
        token: String,
        completion: @escaping (Result<ContextMenu, Error>) -> Void
    ) {
        var body = tvContext
        body["panelId"] = ContextMenu.panelId
        body["params"] = params
        execute(
            urlString: "\(baseURL)\(InnertubeEndpoint.getPanel)",
            body: body,
            headers: authHeaders(token: token),
            logTag: "getPanel"
        ) { json -> ContextMenu? in
            let channel = InnertubeClient.firstRenderer(in: json, named: "browseEndpoint")
            return ContextMenu(
                channelId: channel?["browseId"] as? String,
                feedbackActions: FeedbackActionParser.actions(in: json)
            )
        } completion: { completion($0) }
    }
}
