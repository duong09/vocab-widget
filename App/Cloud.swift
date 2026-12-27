import SwiftUI

/// Đồng bộ tiến độ của người đang đăng nhập. Máy luôn học trên dữ liệu của chính nó, mạng chỉ để trao đổi bản mới.
@MainActor
final class Cloud: ObservableObject {
    enum Status: Equatable {
        case idle, working
        case failed(String)
    }

    /// Tài khoản và máy đều có tiến độ, cần người học chọn cách ghép.
    struct Choice: Identifiable {
        let id = UUID()
        let account: Account
        let remote: RemoteCopy?
        /// Tiến độ trên máy là của một tài khoản khác.
        let foreign: Bool
    }

    static let shared = Cloud()

    @Published private(set) var account: Account?
    @Published private(set) var status = Status.idle
    @Published private(set) var last: Date?
    @Published var choice: Choice?

    /// Chạy sau khi tiến độ trên máy đổi vì có bản từ máy khác.
    var changed: () -> Void = {}

    private static let attempts = 4
    private static let ownerKey = "cloud.owner", lastKey = "cloud.last"
    private static let longestWait: TimeInterval = 6 * 3600

    private let firebase: Firebase?
    private var failures = 0
    private var retryAt = Date.distantPast
    private var soon: Task<Void, Never>?
    private var background = UIBackgroundTaskIdentifier.invalid

    /// Tài khoản mà tiến độ trên máy đang thuộc về.
    private var owner: String? {
        get { UserDefaults.standard.string(forKey: Self.ownerKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.ownerKey) }
    }

    var available: Bool { firebase != nil }

    private init() {
        firebase = FirebaseConfig.main.map(Firebase.init)
        account = firebase == nil ? nil : AccountVault.load()
        last = UserDefaults.standard.object(forKey: Self.lastKey) as? Date
    }

    #if DEBUG
    /// Trạng thái giả để chụp ảnh màn hình.
    func pose(_ name: String) {
        let sample = Account(uid: "mau", email: "nguoihoc@example.com", refresh: "")
        switch name {
        case "in": (account, last) = (sample, .now)
        case "late": (account, last, status) = (sample, .now.addingTimeInterval(-3 * 86_400), .failed("Chưa kết nối được. App sẽ tự thử lại, bạn vẫn học bình thường."))
        case "merge": choice = Choice(account: sample, remote: nil, foreign: false)
        case "foreign": choice = Choice(account: sample, remote: nil, foreign: true)
        default: break
        }
    }
    #endif

    // MARK: Tài khoản

    func signIn() async {
        guard let firebase, status != .working else { return }
        status = .working
        do {
            let new = try await firebase.signIn()
            let remote = try await firebase.fetch(new)
            let learning = Self.learning
            if owner != nil && owner != new.uid || owner == nil && learning && remote != nil {
                status = .idle
                choice = Choice(account: new, remote: remote, foreign: owner != nil)
                return
            }
            // Máy chưa có tiến độ thì nhận nguyên bản của tài khoản. Gộp sẽ sai nếu máy này từng bấm xóa hết.
            if !learning, let remote { try await adopt(remote) }
            link(new)
        } catch {
            fail(error)
            return
        }
        status = .idle
        await sync(force: true)
    }

    /// `merge` gộp tiến độ trên máy vào tài khoản. Ngược lại thì máy chỉ dùng tiến độ của tài khoản.
    func settle(_ choice: Choice, merge: Bool) async {
        self.choice = nil
        guard status != .working else { return }
        status = .working
        do {
            if !merge {
                try await adopt(choice.remote)
            } else if let remote = choice.remote {
                _ = try await Self.core("restore", remote.body)
            }
            link(choice.account)
        } catch {
            fail(error)
            return
        }
        status = .idle
        changed()
        await sync(force: true)
    }

    func dismissChoice() async {
        choice = nil
        await firebase?.forget()
    }

    /// Xóa tiến độ trên máy chỉ sau khi đã gửi xong, để không mất phần chưa đồng bộ.
    func signOut(clear: Bool) async {
        if clear {
            guard await sync(force: true) else { return }
            do {
                try await adopt(nil)
            } catch {
                fail(error)
                return
            }
            owner = nil
        }
        await leave()
        if clear { changed() }
    }

    /// Bắt đăng nhập lại để chắc đúng chủ tài khoản. Tiến độ trên máy được giữ.
    func delete() async {
        guard let firebase, let current = account, status != .working else { return }
        status = .working
        do {
            let again = try await firebase.signIn()
            guard again.uid == current.uid else {
                await firebase.forget()
                status = .failed("Bạn vừa chọn một tài khoản Google khác. Chưa xóa gì cả.")
                return
            }
            try await firebase.erase(again)
            owner = nil
            await leave()
        } catch {
            fail(error)
        }
    }

    private func link(_ new: Account) {
        if owner != new.uid { remember(nil) }
        owner = new.uid
        account = new
        AccountVault.save(new)
        (failures, retryAt) = (0, .distantPast)
    }

    private func leave() async {
        soon?.cancel()
        account = nil
        AccountVault.save(nil)
        remember(nil)
        status = .idle
        await firebase?.forget()
    }

    private func remember(_ date: Date?) {
        last = date
        UserDefaults.standard.set(date, forKey: Self.lastKey)
    }

    // MARK: Đồng bộ

    /// Gọi sau mỗi lần học. Đợi một chút để cả một lượt học chỉ gửi một lần.
    func later() {
        guard account != nil else { return }
        soon?.cancel()
        soon = Task {
            try? await Task.sleep(for: .seconds(20))
            if !Task.isCancelled { await sync() }
        }
    }

    /// Xin iOS thêm thời gian để gửi xong khi người học rời app.
    func leaving() {
        guard account != nil else { return }
        soon?.cancel()
        endBackground()
        background = UIApplication.shared.beginBackgroundTask(withName: "sync") { [weak self] in
            MainActor.assumeIsolated { self?.endBackground() }
        }
        Task {
            await sync()
            endBackground()
        }
    }

    private func endBackground() {
        guard background != .invalid else { return }
        UIApplication.shared.endBackgroundTask(background)
        background = .invalid
    }

    /// Trả về true khi máy và tài khoản đã giống nhau. `force` bỏ qua khoảng chờ sau lần lỗi trước.
    @discardableResult
    func sync(force: Bool = false) async -> Bool {
        guard let firebase, let account, owner == account.uid, status != .working, force || retryAt <= .now else { return false }
        status = .working
        do {
            try await exchange(firebase, account)
            (failures, retryAt) = (0, .distantPast)
            remember(.now)
            status = .idle
            return true
        } catch {
            fail(error)
            return false
        }
    }

    private func exchange(_ firebase: Firebase, _ account: Account) async throws {
        var attempt = 0
        while true {
            attempt += 1
            let remote = try await firebase.fetch(account)
            if remote == nil {
                // Từng đồng bộ mà nay không còn bản nào: có thể tài khoản đã bị xóa ở máy khác, nên đừng tự tạo lại.
                if last != nil { try await firebase.check(account) }
                guard Self.learning else { return }
            }
            let merged = try await Self.core(remote == nil ? "backup" : "merge", remote?.body)
            if merged.changed { changed() }
            guard merged.upload else { return }
            do {
                return try await firebase.store(merged.body, over: remote, account)
            } catch CloudError.conflict where attempt < Self.attempts {
                try await Task.sleep(for: .milliseconds(Int.random(in: 200...800) * attempt))
            }
        }
    }

    private func fail(_ error: Error) {
        switch error {
        case CloudError.cancelled, is CancellationError:
            status = .idle
            return
        case CloudError.signedOut:
            // Giữ `owner` để lần sau đăng nhập đúng người thì gộp tiếp, không phải hỏi lại.
            account = nil
            AccountVault.save(nil)
            status = .failed("Phiên đăng nhập đã hết hạn. Bạn đăng nhập lại để tiếp tục đồng bộ.")
            return
        case CoreError.message(let text):
            status = .failed(text)
        case CloudError.offline:
            status = .failed("Chưa kết nối được. App sẽ tự thử lại, bạn vẫn học bình thường.")
        case CloudError.refused(413):
            status = .failed("Tiến độ quá lớn nên chưa gửi được. Bạn lưu ra tệp để giữ an toàn nhé.")
        case CloudError.refused(let code):
            status = .failed("Máy chủ chưa nhận (mã \(code)). App sẽ tự thử lại, bạn vẫn học bình thường.")
        default:
            status = .failed("Chưa đồng bộ được. App sẽ tự thử lại, bạn vẫn học bình thường.")
        }
        failures += 1
        retryAt = .now.addingTimeInterval(min(Self.longestWait, 60 * pow(2, Double(min(failures, 10) - 1))))
    }

    // MARK: Lõi

    private enum CoreError: Error {
        case message(String)
    }

    private struct Merged {
        let body: Data
        let changed, upload: Bool
    }

    private static var learning: Bool {
        let today: Today? = Core.call("today")
        return today?.onboarded ?? false
    }

    private func adopt(_ remote: RemoteCopy?) async throws {
        _ = try await Self.core("adopt", remote?.body)
        changed()
    }

    /// Chạy ngoài luồng giao diện vì bản tiến độ có thể tới vài trăm KB.
    private nonisolated static func core(_ op: String, _ remote: Data?) async throws -> Merged {
        var args: [String: Any] = [:]
        if let remote { args["remote"] = try JSONSerialization.jsonObject(with: remote) }
        guard let reply = Core.object(op, args) else { throw CoreError.message("Không đọc được tiến độ. Bạn mở lại app rồi thử nhé.") }
        if let problem = (reply["error"] ?? reply["saveError"]) as? String { throw CoreError.message(problem) }
        let body = try (reply["send"] ?? reply["backup"]).map { try JSONSerialization.data(withJSONObject: $0) } ?? Data()
        return Merged(body: body, changed: reply["changed"] as? Bool ?? false, upload: reply["upload"] as? Bool ?? true)
    }
}
