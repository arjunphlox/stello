import Foundation
import Security

/// HTTP client for the Stello Worker's `/api/sync/*` routes (the web copy of the library).
/// Wire shapes match `src/lib/sync.js`; see docs/plans/apple-web-sync.md.
nonisolated struct SyncAPI: Sendable {
    static let baseURL = URL(string: "https://stello.arjunphlox.workers.dev")!

    let token: String
    var session: URLSession = .shared

    /// Rows keep raw JSON values, so this page is parsed by `pull`, not `Decodable`.
    struct PullPage: Sendable {
        let items: [SyncWire.Row]
        let cursor: Int
        let more: Bool
    }

    struct PushResult: Decodable, Sendable {
        struct Entry: Decodable, Sendable { let id: String?; let status: String }
        let results: [Entry]
        let cursor: Int
    }

    struct ImageResult: Decodable, Sendable { let path: String }

    enum Failure: Error, Sendable {
        case unauthorized
        case server(Int, String)
    }

    func pull(since: Int, limit: Int = 500) async throws -> PullPage {
        var url = URLComponents(url: Self.baseURL.appending(path: "api/sync/pull"), resolvingAgainstBaseURL: false)!
        url.queryItems = [.init(name: "since", value: String(since)), .init(name: "limit", value: String(limit))]
        let data = try await fetch(URLRequest(url: url.url!))
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = json["items"] as? [[String: Any]],
              let cursor = json["cursor"] as? Int else {
            throw Failure.server(200, "malformed pull page")
        }
        return PullPage(items: items.compactMap(SyncWire.Row.init), cursor: cursor, more: json["more"] as? Bool ?? false)
    }

    func push(_ changes: [SyncWire.Change]) async throws -> PushResult {
        var request = URLRequest(url: Self.baseURL.appending(path: "api/sync/push"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["changes": changes.map(\.json)])
        return try await send(request)
    }

    func uploadImage(_ data: Data, contentType: String) async throws -> String {
        var request = URLRequest(url: Self.baseURL.appending(path: "api/sync/image"))
        request.httpMethod = "PUT"
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        let result: ImageResult = try await send(request)
        return result.path
    }

    // MARK: Profile (/api/me/profile, see src/lib/profile.js)

    struct Profile: Decodable, Sendable {
        struct Clock: Decodable, Sendable {
            var name = 0
            var designation = 0
            var avatar = 0
        }
        let name: String
        let designation: String
        let avatar_path: String?
        /// Missing from a Worker older than profile sync: every field counts as clock 0.
        let clock: Clock?
    }

    func profile() async throws -> Profile {
        try await send(URLRequest(url: Self.baseURL.appending(path: "api/me/profile")))
    }

    /// Sends only the given fields, each with when it changed here.
    func putProfile(_ fields: [String: String], clock: [String: Int]) async throws -> Profile {
        var request = URLRequest(url: Self.baseURL.appending(path: "api/me/profile"))
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = fields
        body["clock"] = clock
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(request)
    }

    func uploadAvatar(_ data: Data, contentType: String, clock: Int) async throws -> Profile {
        var request = URLRequest(url: profileURL(clock: clock))
        request.httpMethod = "POST"
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        return try await send(request)
    }

    func deleteAvatar(clock: Int) async throws -> Profile {
        var request = URLRequest(url: profileURL(clock: clock))
        request.httpMethod = "DELETE"
        return try await send(request)
    }

    private func profileURL(clock: Int) -> URL {
        var url = URLComponents(url: Self.baseURL.appending(path: "api/me/profile"), resolvingAgainstBaseURL: false)!
        url.queryItems = [.init(name: "clock", value: String(clock))]
        return url.url!
    }

    // MARK: Audience sharing (src/routes/sharing.js)

    /// Sends the whole local copy with its clocks; the reply is the merged result.
    func putSharing(_ settings: SharingSettings) async throws -> SharingSettings {
        var request = URLRequest(url: Self.baseURL.appending(path: "api/me/sharing"))
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(settings)
        return try await send(request)
    }

    nonisolated struct ShareLink: Decodable, Identifiable, Sendable {
        nonisolated struct Filter: Codable, Equatable, Sendable {
            var kinds: [String]?
            var tags: [String]?
            var collection: String?
            var project: String?
            var from: String?
            var to: String?
        }
        let id: String
        let audience_id: String
        let label: String
        let filter: Filter
        let url: String
        let expires_at: Int?
        let revoked_at: Int?
        let active: Bool
        let view_count: Int
        let last_viewed_at: Int?
        let created_at: Int
    }

    private struct ShareLinkList: Decodable { let links: [ShareLink] }

    /// Links live only on the web, so this needs a connection.
    func shareLinks() async throws -> [ShareLink] {
        let list: ShareLinkList = try await send(URLRequest(url: Self.baseURL.appending(path: "api/share-links")))
        return list.links
    }

    func createShareLink(audienceID: String, label: String? = nil, filter: ShareLink.Filter? = nil, expiresAt: Int? = nil) async throws -> ShareLink {
        var body: [String: Any] = ["audience_id": audienceID]
        if let label { body["label"] = label }
        if let filter, let data = try? JSONEncoder().encode(filter), let json = try? JSONSerialization.jsonObject(with: data) { body["filter"] = json }
        if let expiresAt { body["expires_at"] = expiresAt }
        return try await sendJSON("api/share-links", method: "POST", body: body)
    }

    /// `changes` uses the web's names: label, filter, expires_at (NSNull = never),
    /// rotate (true = new URL), revoked (true/false).
    func updateShareLink(_ id: String, _ changes: [String: Any]) async throws -> ShareLink {
        try await sendJSON("api/share-links/\(id)", method: "PATCH", body: changes)
    }

    func revokeShareLink(_ id: String) async throws -> ShareLink {
        var request = URLRequest(url: Self.baseURL.appending(path: "api/share-links/\(id)"))
        request.httpMethod = "DELETE"
        return try await send(request)
    }

    private func sendJSON<T: Decodable>(_ path: String, method: String, body: [String: Any]) async throws -> T {
        var request = URLRequest(url: Self.baseURL.appending(path: path))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(request)
    }

    /// Bytes behind a `/img/<key>` path (or any absolute URL).
    func downloadImage(path: String) async throws -> Data {
        let url = path.hasPrefix("http") ? URL(string: path)! : Self.baseURL.appending(path: String(path.dropFirst()))
        let (data, response) = try await session.data(from: url)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw Failure.server(code, "image") }
        return data
    }

    private func send<T: Decodable>(_ request: URLRequest) async throws -> T {
        try JSONDecoder().decode(T.self, from: await fetch(request))
    }

    private func fetch(_ request: URLRequest) async throws -> Data {
        var request = request
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 60
        let (data, response) = try await session.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw Failure.unauthorized }
        guard (200..<300).contains(code) else {
            throw Failure.server(code, String(decoding: data.prefix(300), as: UTF8.self))
        }
        return data
    }
}

/// The device's sign-in to the Stello web account. One Sign in with Apple, exchanged
/// for a long-lived device token kept in the Keychain.
@Observable
@MainActor
final class SyncAccount {
    static let shared = SyncAccount()

    private(set) var isSignedIn = false
    private(set) var lastError: String?

    private nonisolated static let service = "com.arjunphlox.Stello.webSync"
    private nonisolated static let account = "deviceToken"

    private init() { isSignedIn = Self.readToken() != nil }

    /// No server to talk to any more (folder web app step 4, Dec 3 2026), so nothing
    /// (sync, profile, the old canvas copy) calls it, even with a saved sign-in.
    nonisolated static var api: SyncAPI? { nil }

    /// `identityToken` from `ASAuthorizationAppleIDCredential`; `nonce` is the raw nonce
    /// whose SHA-256 went into the request.
    func signIn(identityToken: Data, nonce: String?) async {
        lastError = nil
        do {
            var request = URLRequest(url: SyncAPI.baseURL.appending(path: "api/auth/apple/native"))
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            var body: [String: Any] = [
                "identityToken": String(decoding: identityToken, as: UTF8.self),
                "deviceName": Self.deviceName,
            ]
            if let nonce { body["nonce"] = nonce }
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, response) = try await URLSession.shared.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let token = json["token"] as? String
            else {
                lastError = "Couldn't sign in (\(code))."
                return
            }
            Self.writeToken(token)
            isSignedIn = true
            SyncBridge.requestSync(reason: "signed in")
        } catch {
            lastError = error.localizedDescription
        }
    }

    func signOut() {
        Self.deleteToken()
        isSignedIn = false
        SyncBridge.resetState()
    }

    /// Called when the server rejects the token (revoked or expired).
    nonisolated static func tokenRejected() {
        deleteToken()
        Task { @MainActor in shared.isSignedIn = false }
    }

    private static var deviceName: String {
        #if os(macOS)
        Host.current().localizedName ?? "Mac"
        #else
        "iPhone"
        #endif
    }

    // MARK: Keychain

    private nonisolated static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecUseDataProtectionKeychain as String: true,
        ]
    }

    nonisolated static func readToken() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    private nonisolated static func writeToken(_ token: String) {
        deleteToken()
        var q = query
        q[kSecValueData as String] = Data(token.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock // background refresh
        SecItemAdd(q as CFDictionary, nil)
    }

    private nonisolated static func deleteToken() {
        SecItemDelete(query as CFDictionary)
    }
}
