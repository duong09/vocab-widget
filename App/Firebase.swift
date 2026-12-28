import AuthenticationServices
import CryptoKit
import Foundation
import Security
import UIKit

/// Cấu hình công khai của dự án Firebase, đọc từ GoogleService-Info.plist. Không có tệp này thì app không hiện phần đăng nhập.
struct FirebaseConfig {
    let apiKey, clientID, scheme, project: String

    static let main: FirebaseConfig? = {
        guard let url = Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let all = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let key = all["API_KEY"] as? String, let client = all["CLIENT_ID"] as? String,
              let scheme = all["REVERSED_CLIENT_ID"] as? String, let project = all["PROJECT_ID"] as? String
        else { return nil }
        return FirebaseConfig(apiKey: key, clientID: client, scheme: scheme, project: project)
    }()
}

struct Account: Codable, Equatable {
    enum Provider: String, Codable { case google, password }

    let uid, email: String
    var refresh: String
    /// Trống với tài khoản đã lưu từ bản 0.14, lúc đó chỉ có Google.
    var provider: Provider?

    var usesPassword: Bool { provider == .password }
}

enum CloudError: Error {
    /// Người học tự đóng trang đăng nhập.
    case cancelled
    case offline
    /// Phiên đăng nhập hết hiệu lực hoặc tài khoản đã bị xóa.
    case signedOut
    /// Máy khác vừa ghi trước.
    case conflict
    /// Mã HTTP và lý do ngắn của Firebase, ví dụ `EMAIL_EXISTS`. Lý do trống khi máy chủ không nói.
    case refused(Int, String = "")
}

/// Bản tiến độ trên máy chủ. `body` là JSON do lõi viết, app chỉ nén và chuyển đi.
struct RemoteCopy {
    let body: Data
    let version: Int
    let updated: String
}

/// Ô sao lưu trên tài khoản. Bảy ô tự động theo ngày trong tuần, nên bản mới thay bản của tuần trước.
enum BackupSlot: String, CaseIterable {
    case d0, d1, d2, d3, d4, d5, d6, manual, reset

    static func today(_ date: Date = .now) -> BackupSlot {
        allCases[Calendar(identifier: .gregorian).component(.weekday, from: date) - 1]
    }

    var name: String {
        switch self {
        case .manual: "Bạn tự lưu"
        case .reset: "Trước khi xóa hết"
        default: "Tự động"
        }
    }
}

struct SavedCopy: Identifiable, Equatable {
    let slot: BackupSlot
    let at: Date

    var id: BackupSlot { slot }
}

/// Gọi thẳng API web của Google và Firebase, để app không phải kèm bộ thư viện Firebase.
actor Firebase {
    private struct Token {
        let id, uid: String
        let until: Date
    }

    /// Khớp với giới hạn trong firestore.rules.
    private static let most = 900_000
    private static let schema = 1

    private let config: FirebaseConfig
    private let web = URLSession(configuration: .ephemeral)
    private var token: Token?

    init(_ config: FirebaseConfig) { self.config = config }

    // MARK: Đăng nhập

    func signIn() async throws -> Account {
        // Trang của Google không báo được là mất mạng, nên thử kết nối trước khi mở.
        _ = try await send(request("https://accounts.google.com/.well-known/openid-configuration"))
        let verifier = Self.random(), state = Self.random()
        let back = "\(config.scheme):/oauth2redirect"
        var page = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")
        page?.queryItems = [
            "client_id": config.clientID, "redirect_uri": back, "response_type": "code", "scope": "openid email",
            "code_challenge": Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8)))), "code_challenge_method": "S256",
            "state": state, "prompt": "select_account",
        ].map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let start = page?.url else { throw CloudError.refused(0) }
        let answer = URLComponents(url: try await WebSignIn.open(start, scheme: config.scheme), resolvingAgainstBaseURL: false)?.queryItems ?? []
        let value = { (name: String) in answer.first { $0.name == name }?.value }
        // `state` sai nghĩa là câu trả lời không phải cho lần đăng nhập này.
        guard value("state") == state, let code = value("code") else { throw CloudError.cancelled }

        let google = try await send(form("https://oauth2.googleapis.com/token", [
            "client_id": config.clientID, "code": code, "code_verifier": verifier, "grant_type": "authorization_code", "redirect_uri": back,
        ]))
        guard let proof = google["id_token"] as? String else { throw CloudError.refused(0) }
        let reply = try await send(json(identity("accounts:signInWithIdp"), [
            "postBody": "id_token=\(proof)&providerId=google.com", "requestUri": "http://localhost", "returnSecureToken": true,
        ]))
        return try accept(reply, .google)
    }

    func signIn(email: String, password: String) async throws -> Account {
        try accept(await send(json(identity("accounts:signInWithPassword"), Self.secret(email, password))), .password)
    }

    func signUp(email: String, password: String) async throws -> Account {
        try accept(await send(json(identity("accounts:signUp"), Self.secret(email, password))), .password)
    }

    private static func secret(_ email: String, _ password: String) -> [String: Any] {
        ["email": email, "password": password, "returnSecureToken": true]
    }

    private func accept(_ reply: [String: Any], _ provider: Account.Provider) throws -> Account {
        guard let uid = reply["localId"] as? String, let id = reply["idToken"] as? String, let refresh = reply["refreshToken"] as? String
        else { throw CloudError.refused(0) }
        keep(id, of: uid, seconds: reply["expiresIn"])
        return Account(uid: uid, email: reply["email"] as? String ?? "", refresh: refresh, provider: provider)
    }

    func mailReset(_ email: String) async throws {
        try await mail(["requestType": "PASSWORD_RESET", "email": email])
    }

    func mailVerification(_ account: Account) async throws {
        try await mail(["requestType": "VERIFY_EMAIL", "idToken": try await idToken(account)])
    }

    private func mail(_ body: [String: Any]) async throws {
        var r = try json(identity("accounts:sendOobCode"), body)
        r.setValue("vi", forHTTPHeaderField: "X-Firebase-Locale")
        _ = try await send(r)
    }

    /// Người học đã bấm liên kết trong thư xác minh chưa.
    func verified(_ account: Account) async throws -> Bool {
        let reply = try await send(json(identity("accounts:lookup"), ["idToken": try await idToken(account)]))
        guard let user = (reply["users"] as? [[String: Any]])?.first else { throw CloudError.refused(0) }
        return user["emailVerified"] as? Bool ?? false
    }

    func forget() { token = nil }

    /// Hỏi lại Google xem tài khoản còn không, thay vì tin mã đã có.
    func check(_ account: Account) async throws {
        token = nil
        _ = try await idToken(account)
    }

    private func idToken(_ account: Account) async throws -> String {
        if let token, token.uid == account.uid, token.until > .now { return token.id }
        do {
            let reply = try await send(form("https://securetoken.googleapis.com/v1/token?key=\(config.apiKey)", [
                "grant_type": "refresh_token", "refresh_token": account.refresh,
            ]))
            guard let id = reply["id_token"] as? String else { throw CloudError.refused(0) }
            keep(id, of: account.uid, seconds: reply["expires_in"])
            return id
        } catch CloudError.refused(400, _) {
            throw CloudError.signedOut
        }
    }

    private func keep(_ id: String, of uid: String, seconds: Any?) {
        // Bỏ mã sớm 1 phút để không hết hạn giữa chừng.
        let life = (seconds as? String).flatMap(Double.init) ?? 3600
        token = Token(id: id, uid: uid, until: .now.addingTimeInterval(life - 60))
    }

    // MARK: Tiến độ

    private var root: String { "projects/\(config.project)/databases/(default)/documents" }

    private func learner(_ account: Account) -> String { "\(root)/learners/\(account.uid)" }

    private func backup(_ slot: BackupSlot, _ account: Account) -> String { "\(learner(account))/backups/\(slot.rawValue)" }

    private func address(_ name: String) -> String { "https://firestore.googleapis.com/v1/\(name)" }

    func fetch(_ account: Account) async throws -> RemoteCopy? {
        do {
            let reply = try await send(signed(request(address(learner(account))), account))
            guard let fields = reply["fields"] as? [String: [String: Any]], let updated = reply["updateTime"] as? String,
                  let version = (fields["version"]?["integerValue"] as? String).flatMap(Int.init)
            else { throw CloudError.refused(0) }
            return RemoteCopy(body: try Self.unpack(reply), version: version, updated: updated)
        } catch CloudError.refused(404, _) {
            return nil
        }
    }

    /// Chỉ ghi khi bản trên máy chủ vẫn là bản `old` đã tải.
    func store(_ body: Data, over old: RemoteCopy?, _ account: Account) async throws {
        let expected: [String: Any] = if let old { ["updateTime": old.updated] } else { ["exists": false] }
        var write = try Self.write(learner(account), body, extra: ["version": ["integerValue": "\((old?.version ?? 0) + 1)"]])
        write["currentDocument"] = expected
        do {
            try await commit([write], account)
        } catch CloudError.refused(let code, _) where [400, 403, 409].contains(code) {
            // Bản cũ bị quy tắc bảo mật chặn trước khi tới bước so giờ, nên 403 ở đây cũng là máy khác ghi trước.
            throw CloudError.conflict
        }
    }

    private static func write(_ name: String, _ body: Data, extra: [String: Any] = [:]) throws -> [String: Any] {
        let packed = try (body as NSData).compressed(using: .zlib) as Data
        guard packed.count <= most else { throw CloudError.refused(413) }
        let fields: [String: Any] = ["schema": ["integerValue": "\(schema)"], "data": ["bytesValue": packed.base64EncodedString()]]
        return [
            "update": ["name": name, "fields": fields.merging(extra) { $1 }],
            "updateTransforms": [["fieldPath": "savedAt", "setToServerValue": "REQUEST_TIME"]],
        ]
    }

    private static func unpack(_ document: [String: Any]) throws -> Data {
        let fields = document["fields"] as? [String: [String: Any]]
        guard let packed = (fields?["data"]?["bytesValue"] as? String).flatMap({ Data(base64Encoded: $0) }),
              let body = try? (packed as NSData).decompressed(using: .zlib) as Data
        else { throw CloudError.refused(0) }
        return body
    }

    private func commit(_ writes: [[String: Any]], _ account: Account) async throws {
        _ = try await send(signed(json(address("\(root):commit"), ["writes": writes]), account))
    }

    // MARK: Sao lưu

    func save(_ body: Data, in slot: BackupSlot, _ account: Account) async throws {
        try await commit([Self.write(backup(slot, account), body)], account)
    }

    func load(_ slot: BackupSlot, _ account: Account) async throws -> Data {
        try Self.unpack(await send(signed(request(address(backup(slot, account))), account)))
    }

    /// Chỉ hỏi giờ lưu, không tải nội dung các bản.
    func copies(_ account: Account) async throws -> [SavedCopy] {
        let list = "\(address(learner(account)))/backups?mask.fieldPaths=savedAt&pageSize=\(BackupSlot.allCases.count)"
        let reply = try await send(signed(request(list), account))
        return (reply["documents"] as? [[String: Any]] ?? []).compactMap { d in
            let fields = d["fields"] as? [String: [String: Any]]
            guard let name = d["name"] as? String, let slot = name.split(separator: "/").last.flatMap({ BackupSlot(rawValue: String($0)) }),
                  let time = fields?["savedAt"]?["timestampValue"] as? String,
                  // Bỏ phần lẻ của giây, vì số chữ số của nó thay đổi.
                  let at = ISO8601DateFormatter().date(from: "\(time.prefix(19))Z")
            else { return nil }
            return SavedCopy(slot: slot, at: at)
        }
    }

    /// Xóa tiến độ và các bản sao lưu trước, vì xóa tài khoản xong thì không còn quyền xóa chúng.
    func erase(_ account: Account) async throws {
        let names = BackupSlot.allCases.map { backup($0, account) } + [learner(account)]
        do {
            try await commit(names.map { ["delete": $0] }, account)
        } catch CloudError.refused(403, _) {
            // Máy chủ chưa có quy tắc cho phần sao lưu, nên cũng chưa có bản nào để xóa.
            var drop = request(address(learner(account)))
            drop.httpMethod = "DELETE"
            _ = try await send(signed(drop, account))
        }
        _ = try await send(json(identity("accounts:delete"), ["idToken": try await idToken(account)]))
        token = nil
    }

    // MARK: Gửi và nhận

    private func identity(_ call: String) -> String { "https://identitytoolkit.googleapis.com/v1/\(call)?key=\(config.apiKey)" }

    private func request(_ address: String) -> URLRequest {
        guard let url = URL(string: address) else { preconditionFailure("địa chỉ sai: \(address)") }
        return URLRequest(url: url, timeoutInterval: 20)
    }

    private func form(_ address: String, _ values: [String: String]) -> URLRequest {
        let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let body = values.map { "\($0)=\($1.addingPercentEncoding(withAllowedCharacters: safe) ?? "")" }.joined(separator: "&")
        return post(address, Data(body.utf8), type: "application/x-www-form-urlencoded")
    }

    private func json(_ address: String, _ body: [String: Any]) throws -> URLRequest {
        post(address, try JSONSerialization.data(withJSONObject: body), type: "application/json")
    }

    private func post(_ address: String, _ body: Data, type: String) -> URLRequest {
        var r = request(address)
        r.httpMethod = "POST"
        r.httpBody = body
        r.setValue(type, forHTTPHeaderField: "Content-Type")
        return r
    }

    private func signed(_ plain: URLRequest, _ account: Account) async throws -> URLRequest {
        var r = plain
        r.setValue("Bearer \(try await idToken(account))", forHTTPHeaderField: "Authorization")
        return r
    }

    private func send(_ request: URLRequest) async throws -> [String: Any] {
        let answer: (Data, URLResponse)
        do {
            answer = try await web.data(for: request)
        } catch {
            throw CloudError.offline
        }
        let code = (answer.1 as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            // 429 là hết hạn mức trong ngày, 5xx là máy chủ bận. Cả hai chỉ cần thử lại sau.
            throw code == 429 || code >= 500 ? CloudError.offline : CloudError.refused(code, Self.reason(answer.0))
        }
        return (try? JSONSerialization.jsonObject(with: answer.0) as? [String: Any]) ?? [:]
    }

    /// Firebase viết lý do ở đầu lời báo, ví dụ "WEAK_PASSWORD : Password should be at least 6 characters".
    private static func reason(_ body: Data) -> String {
        let reply = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        let message = (reply?["error"] as? [String: Any])?["message"] as? String
        return message?.components(separatedBy: " : ").first ?? ""
    }

    private static func random() -> String {
        base64URL(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) })
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}

/// Mở trang đăng nhập của Google trong app. Quay lại bằng địa chỉ của mã đăng nhập Google nên không phụ thuộc mã app,
/// vốn bị iloader gắn thêm mã tài khoản Apple.
@MainActor
private final class WebSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    static func open(_ url: URL, scheme: String) async throws -> URL {
        let page = WebSignIn()
        defer { page.session = nil }
        return try await withCheckedThrowingContinuation { done in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { back, _ in
                if let back { done.resume(returning: back) } else { done.resume(throwing: CloudError.cancelled) }
            }
            session.presentationContextProvider = page
            page.session = session
            session.start()
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
    }
}

/// Giữ phiên đăng nhập trong Keychain, chỉ ở máy này và không vào bản sao lưu.
enum AccountVault {
    private static let query: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword, kSecAttrService: "sumhy.account", kSecAttrAccount: "google",
    ]

    static func load() -> Account? {
        var found: CFTypeRef?
        let ask = query.merging([kSecReturnData: true]) { $1 }
        guard SecItemCopyMatching(ask as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return try? JSONDecoder().decode(Account.self, from: data)
    }

    static func save(_ account: Account?) {
        SecItemDelete(query as CFDictionary)
        guard let account, let data = try? JSONEncoder().encode(account) else { return }
        let item = query.merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 }
        SecItemAdd(item as CFDictionary, nil)
    }
}
