import CryptoKit
import Foundation
import Observation
import Security

/// The optional connection to MX Training Planner. Logging in and creating an account happen on the
/// planner's own page – the app only gets a token, kept in the keychain, and a copy of the calendar
/// so it can be shown without internet.
@MainActor
@Observable
final class PlannerSync {
    /// One attempt to connect: the page to open and the secrets that prove the answer belongs to it.
    struct ConnectRequest {
        let url: URL
        fileprivate let verifier: String
        fileprivate let state: String
    }

    static let callbackScheme = "mxtraining"

    private(set) var calendar: PlannerCalendar?
    private(set) var updatedAt: Date?
    private(set) var isRefreshing = false
    private var token: String?

    private let client: PlannerClient?
    private let cacheURL: URL

    private struct Cache: Codable {
        let calendar: PlannerCalendar
        let updatedAt: Date
    }

    init(baseURL: URL? = PlannerSync.configuredURL, cacheURL: URL = URL.applicationSupportDirectory.appending(path: "planner.json")) {
        client = baseURL.map { PlannerClient(baseURL: $0) }
        self.cacheURL = cacheURL
        guard client != nil else { return }
        // The keychain outlives the app: without the cached calendar this is a new install, which starts unconnected.
        if let data = try? Data(contentsOf: cacheURL), let cache = try? JSONDecoder().decode(Cache.self, from: data), let saved = PlannerToken.load() {
            token = saved
            calendar = cache.calendar
            updatedAt = cache.updatedAt
        } else {
            PlannerToken.delete()
        }
    }

    /// The planner's address, `MXPlannerURL` in Info.plist. The planner is hidden while it is empty.
    nonisolated static var configuredURL: URL? {
        var text = Bundle.main.object(forInfoDictionaryKey: "MXPlannerURL") as? String
        #if DEBUG
        // Test mode: -plannerURL <address> uses another planner, e.g. one with test data.
        text = UserDefaults.standard.string(forKey: "plannerURL") ?? text
        #endif
        guard let url = text?.nilIfBlank.flatMap(URL.init(string:)), url.scheme == "https", url.host() != nil else { return nil }
        return url
    }

    var isAvailable: Bool { client != nil }
    var isConnected: Bool { token != nil }
    /// The planner's web page.
    var websiteURL: URL? { client?.baseURL }

    func isAdded(_ sessionID: UUID) -> Bool { calendar?.training(from: sessionID) != nil }

    // MARK: - Connecting

    func connectRequest() -> ConnectRequest? {
        guard let client else { return nil }
        let verifier = Self.randomText()
        let state = Self.randomText()
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URL
        let url = client.baseURL.appending(path: "app/connect").appending(queryItems: [
            URLQueryItem(name: "challenge", value: challenge),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "lang", value: AppLanguage.isSwedish ? "sv" : "en"),
        ])
        return ConnectRequest(url: url, verifier: verifier, state: state)
    }

    /// The planner's page has sent the user back to the app.
    func finishConnecting(_ request: ConnectRequest, callback: URL) async throws {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard let client, value("state") == request.state, let code = value("code") else { throw PlannerError.connectFailed }
        let newToken = try await client.token(code: code, verifier: request.verifier)
        let newCalendar = try await client.calendar(token: newToken)
        guard PlannerToken.save(newToken) else { throw PlannerError.connectFailed }
        token = newToken
        show(newCalendar)
    }

    /// Forgets the planner on this phone. What is saved in the planner stays there.
    func disconnect() {
        if let client, let token {
            // Best effort – without internet the token is still gone from the phone.
            Task { try? await client.disconnect(token: token) }
        }
        forget()
    }

    /// Deletes the account in the planner, with everything in it, and forgets it on this phone.
    /// Sessions in the app stay.
    func deleteAccount() async throws {
        guard let client, let token else { throw PlannerError.notConnected }
        do {
            try await client.deleteAccount(token: token)
        } catch PlannerError.notConnected {
            if token == self.token { forget() }
            throw PlannerError.notConnected
        }
        if token == self.token { forget() }
    }

    // MARK: - Calendar

    func refresh() async throws {
        guard let client, let token, !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        try await update(with: token) { try await client.calendar(token: token) }
    }

    func add(_ entry: PlannerEntry) async throws {
        guard let client, let token else { throw PlannerError.notConnected }
        try await update(with: token) { try await client.add(entry, token: token) }
    }

    private func update(with token: String, _ request: () async throws -> PlannerCalendar) async throws {
        do {
            let latest = try await request()
            // Disconnected (or connected to another account) while waiting.
            guard token == self.token else { return }
            show(latest)
        } catch PlannerError.notConnected {
            if token == self.token { forget() }
            throw PlannerError.notConnected
        }
    }

    private func show(_ latest: PlannerCalendar) {
        let now = Date.now
        calendar = latest
        updatedAt = now
        do {
            try FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(Cache(calendar: latest, updatedAt: now)).write(to: cacheURL, options: .atomic)
        } catch {
            print("Couldn't save the planner calendar: \(error)")
        }
    }

    private func forget() {
        token = nil
        calendar = nil
        updatedAt = nil
        PlannerToken.delete()
        try? FileManager.default.removeItem(at: cacheURL)
    }

    /// 32 random bytes as text (43 characters).
    private static func randomText() -> String {
        Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }).base64URL
    }
}

private extension Data {
    var base64URL: String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// The token in the keychain, on this phone only.
private enum PlannerToken {
    private static let query: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: "se.ladenfors.mxtraining.planner",
        kSecAttrAccount: "token",
    ]

    static func load() -> String? {
        var item: CFTypeRef?
        let search = query.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(search as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ token: String) -> Bool {
        delete()
        let item = query.merging([
            kSecValueData: Data(token.utf8),
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { $1 }
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func delete() {
        SecItemDelete(query as CFDictionary)
    }
}
