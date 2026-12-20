import Foundation
import Observation

/// App-wide state: which server we talk to, plus sidebar data shared across views.
@Observable
final class AppModel {
    private static let serverKey = "serverURL"

    private(set) var serverURL: URL?
    var playlists: [PlaylistSummary] = []
    var tags: [Tag] = []
    var sidebarError: String?

    /// Bumped when a recipe's flags or playlist membership change, so lists can refresh.
    var changeToken = 0

    init() {
        if let saved = UserDefaults.standard.string(forKey: Self.serverKey) {
            serverURL = URL(string: saved)
        }
    }

    var client: APIClient? { serverURL.map { APIClient(baseURL: $0) } }

    /// Parse what the user typed ("nas.tailnet.ts.net:3000") into a base URL.
    static func normalize(_ input: String) -> URL? {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if !s.contains("://") { s = "http://" + s }
        while s.hasSuffix("/") { s.removeLast() }
        guard let url = URL(string: s), url.host() != nil else { return nil }
        return url
    }

    func setServer(_ url: URL?) {
        serverURL = url
        UserDefaults.standard.set(url?.absoluteString, forKey: Self.serverKey)
        playlists = []
        tags = []
    }

    func refreshSidebar() async {
        guard let client else { return }
        do {
            async let p = client.playlists()
            async let t = client.tags()
            (playlists, tags) = try await (p, t)
            sidebarError = nil
        } catch {
            sidebarError = error.localizedDescription
        }
    }

    func noteChange() { changeToken &+= 1 }
}
