import Foundation

enum APIError: LocalizedError {
    case badStatus(Int, String)
    case notHTTP

    var errorDescription: String? {
        switch self {
        case .badStatus(let code, let message):
            message.isEmpty ? "Server returned \(code)." : "Server returned \(code): \(message)"
        case .notHTTP:
            "Unexpected response from the server."
        }
    }
}

/// Thin async client for the Hearth server's JSON API.
struct APIClient {
    let baseURL: URL
    var session: URLSession = .shared

    private static let decoder = JSONDecoder()
    private static let encoder = JSONEncoder()

    /// Turn a server-relative path such as `/api/images/…` into an absolute URL.
    func resolve(_ path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        return URL(string: path, relativeTo: baseURL)?.absoluteURL
    }

    private func url(_ path: String, query: [URLQueryItem] = []) -> URL {
        var url = baseURL.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        return url
    }

    private func perform<T: Decodable>(_ request: URLRequest) async throws -> T {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.notHTTP }
        guard (200..<300).contains(http.statusCode) else {
            // SvelteKit errors come back as { message }.
            let message = (try? JSONDecoder().decode([String: String].self, from: data))?["message"] ?? ""
            throw APIError.badStatus(http.statusCode, message)
        }
        return try Self.decoder.decode(T.self, from: data)
    }

    func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        try await perform(URLRequest(url: url(path, query: query)))
    }

    func send<T: Decodable>(_ method: String, _ path: String, body: (any Encodable)? = nil) async throws -> T {
        var request = URLRequest(url: url(path))
        request.httpMethod = method
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try Self.encoder.encode(body)
        }
        return try await perform(request)
    }

    // MARK: - Endpoints

    func health() async throws -> Health { try await get("api/health") }

    func recipes(_ q: RecipeQuery, offset: Int = 0, limit: Int = 60) async throws -> RecipePage {
        var items: [URLQueryItem] = [
            .init(name: "sort", value: q.sort.rawValue),
            .init(name: "offset", value: String(offset)),
            .init(name: "limit", value: String(limit)),
        ]
        let text = q.text.trimmingCharacters(in: .whitespaces)
        if !text.isEmpty { items.append(.init(name: "q", value: text)) }
        items += q.tags.map { .init(name: "tag", value: $0) }
        if q.favorite { items.append(.init(name: "fav", value: "1")) }
        if q.wantToCook { items.append(.init(name: "want", value: "1")) }
        return try await get("api/recipes", query: items)
    }

    func recipe(_ eid: String) async throws -> RecipeDetail { try await get("api/recipes/\(eid)") }

    func setFlags(_ eid: String, favorite: Bool? = nil, wantToCook: Bool? = nil) async throws -> RecipeFlags {
        struct Body: Encodable { var favorite: Bool?; var wantToCook: Bool? }
        return try await send("PATCH", "api/recipes/\(eid)", body: Body(favorite: favorite, wantToCook: wantToCook))
    }

    func tags() async throws -> [Tag] { (try await get("api/tags") as TagList).tags }

    // Cooking
    func cooks() async throws -> [ActiveCook] { (try await get("api/cooking") as CookList).cooks }

    func startCooking(_ eid: String) async throws { let _: OK = try await send("PUT", "api/recipes/\(eid)/cooking") }

    func finishCooking(_ eid: String) async throws { let _: OK = try await send("DELETE", "api/recipes/\(eid)/cooking") }

    func setProgress(_ eid: String, kind: String, key: String, done: Bool) async throws {
        struct Body: Encodable { let kind: String; let key: String; let done: Bool }
        let _: OK = try await send("POST", "api/recipes/\(eid)/progress", body: Body(kind: kind, key: key, done: done))
    }

    func resetProgress(_ eid: String) async throws { let _: OK = try await send("DELETE", "api/recipes/\(eid)/progress") }

    // Playlists
    func playlists() async throws -> [PlaylistSummary] { (try await get("api/playlists") as PlaylistList).playlists }

    func playlist(_ id: Int) async throws -> PlaylistDetail { try await get("api/playlists/\(id)") }

    func createPlaylist(name: String, seedEid: String? = nil) async throws -> PlaylistSummary {
        struct Body: Encodable { let name: String; let recipeEid: String? }
        return (try await send("POST", "api/playlists", body: Body(name: name, recipeEid: seedEid)) as CreatedPlaylist).playlist
    }

    func renamePlaylist(_ id: Int, name: String) async throws {
        struct Body: Encodable { let name: String }
        let _: OK = try await send("PATCH", "api/playlists/\(id)", body: Body(name: name))
    }

    func deletePlaylist(_ id: Int) async throws { let _: OK = try await send("DELETE", "api/playlists/\(id)") }

    func addToPlaylist(_ id: Int, eid: String) async throws {
        struct Body: Encodable { let eid: String }
        let _: OK = try await send("POST", "api/playlists/\(id)/recipes", body: Body(eid: eid))
    }

    func removeFromPlaylist(_ id: Int, eid: String) async throws {
        struct Body: Encodable { let eid: String }
        let _: OK = try await send("DELETE", "api/playlists/\(id)/recipes", body: Body(eid: eid))
    }

    func reorderPlaylist(_ id: Int, order: [String]) async throws {
        struct Body: Encodable { let order: [String] }
        let _: OK = try await send("PUT", "api/playlists/\(id)/recipes", body: Body(order: order))
    }
}
