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

    /// Danh sách bản sao lưu trên tài khoản.
    enum Shelf: Equatable {
        case loading, ready
        case failed(String)
    }

    static let shared = Cloud()

    @Published private(set) var account: Account?
    @Published private(set) var status = Status.idle
    @Published private(set) var last: Date?
    /// Phiên cũ không còn dùng được. Vẫn cho học, chỉ nhắc đăng nhập lại.
    @Published private(set) var expired = false {
        didSet { UserDefaults.standard.set(expired, forKey: Self.expiredKey) }
    }
    /// Lỗi của lần đăng nhập, tạo hoặc xóa tài khoản gần nhất. Tách khỏi `status` để không làm lùi lịch đồng bộ.
    @Published private(set) var problem = ""
    /// Lời báo thư đã gửi.
    @Published private(set) var notice = ""
    @Published private(set) var unverified = false
    @Published private(set) var copies: [SavedCopy] = []
    @Published private(set) var shelf = Shelf.loading
    @Published var choice: Choice?

    /// Chạy sau khi tiến độ trên máy đổi vì có bản từ máy khác.
    var changed: () -> Void = {}

    private static let attempts = 4
    /// Số lần đợi việc đang chạy xong, mỗi lần 1/4 giây.
    private static let patience = 60
    private static let ownerKey = "cloud.owner", lastKey = "cloud.last", expiredKey = "cloud.expired", backupKey = "cloud.backup."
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

    /// Phải đăng nhập mới dùng được app.
    var locked: Bool { available && account == nil && !expired }

    /// Tiến độ trên máy đang thuộc về một tài khoản đã đăng nhập trước đây.
    var returning: Bool { owner != nil }

    private init() {
        firebase = FirebaseConfig.main.map(Firebase.init)
        last = UserDefaults.standard.object(forKey: Self.lastKey) as? Date
        guard firebase != nil else { return }
        // Keychain còn lại sau khi xóa app. Lúc đó máy không có chủ tiến độ, nên phải đăng nhập để tải tiến độ về.
        account = AccountVault.load().flatMap { $0.uid == owner ? $0 : nil }
        // Còn giờ đồng bộ nghĩa là chưa tự đăng xuất, nên mất phiên ở đây cũng tính là hết hạn.
        expired = account == nil && (last != nil || UserDefaults.standard.bool(forKey: Self.expiredKey))
    }

    #if DEBUG
    private var posed = false

    /// Trạng thái giả để chụp ảnh màn hình.
    func pose(_ name: String) {
        posed = true
        let sample = Account(uid: "mau", email: "nguoihoc@example.com", refresh: "")
        let own = Account(uid: "mau", email: "nguoihoc@example.com", refresh: "", provider: .password)
        switch name {
        case "email", "delete": (account, last, unverified) = (own, .now, true)
        case "error": problem = explain(CloudError.refused(400, "INVALID_LOGIN_CREDENTIALS"))
        case "exists": problem = explain(CloudError.refused(400, "EMAIL_EXISTS"))
        case "offline": problem = explain(CloudError.offline)
        case "reset": notice = Self.resetSent
        case "expired": expired = true
        case "list", "ask":
            (account, shelf) = (sample, .ready)
            copies = [SavedCopy(slot: .manual, at: .now), SavedCopy(slot: .d1, at: .now.addingTimeInterval(-9 * 3600)),
                      SavedCopy(slot: .reset, at: .now.addingTimeInterval(-30 * 3600)), SavedCopy(slot: .d0, at: .now.addingTimeInterval(-33 * 3600))]
        case "empty": (account, shelf) = (sample, .ready)
        case "loading": account = sample
        case "denied": (account, shelf) = (sample, .failed(complaint(CloudError.refused(403))))
        case "nonet": (account, shelf) = (sample, .failed(complaint(CloudError.offline)))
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
        await enter { try await $0.signIn() }
    }

    func signIn(email: String, password: String) async {
        await enter { try await $0.signIn(email: email, password: password) }
    }

    func signUp(email: String, password: String) async {
        await enter {
            let new = try await $0.signUp(email: email, password: password)
            // Không đợi thư: gửi lỗi thì tài khoản vẫn dùng được, và mục Tài khoản có nút gửi lại.
            Task { [firebase = $0] in try? await firebase.mailVerification(new) }
            return new
        }
    }

    private func enter(_ open: (Firebase) async throws -> Account) async {
        guard let firebase, status != .working else { return }
        begin()
        do {
            let new = try await open(firebase)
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
            report(error)
            return
        }
        status = .idle
        await sync(force: true)
    }

    /// `merge` gộp tiến độ trên máy vào tài khoản. Ngược lại thì máy chỉ dùng tiến độ của tài khoản.
    func settle(_ choice: Choice, merge: Bool) async {
        self.choice = nil
        guard status != .working else { return }
        begin()
        do {
            if !merge {
                if choice.foreign { Self.forgetSpeaking() }
                try await adopt(choice.remote)
            } else if let remote = choice.remote {
                _ = try await Self.core("restore", remote.body)
            }
            link(choice.account)
        } catch {
            report(error)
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

    /// Bài luyện nói và chuỗi thử thách chỉ nằm trên máy, nên đổi người học thì xóa.
    private static func forgetSpeaking() {
        TalkBook.clear()
        ChallengeSave.clear()
    }

    /// Xóa tiến độ trên máy chỉ sau khi đã gửi xong, để không mất phần chưa đồng bộ.
    func signOut(clear: Bool) async {
        if clear {
            guard await sync(force: true) else { return }
            do {
                try await adopt(nil)
                Self.forgetSpeaking()
            } catch {
                report(error)
                return
            }
            owner = nil
        }
        await leave()
        if clear { changed() }
    }

    /// Bắt đăng nhập lại để chắc đúng chủ tài khoản. Tiến độ trên máy được giữ. `password` chỉ dùng với tài khoản email.
    func delete(password: String = "") async {
        guard let firebase, let current = account, status != .working else { return }
        begin()
        do {
            let again = try await (current.usesPassword ? firebase.signIn(email: current.email, password: password) : firebase.signIn())
            guard again.uid == current.uid else {
                await firebase.forget()
                (status, problem) = (.idle, "Bạn vừa đăng nhập một tài khoản khác. Chưa xóa gì cả.")
                return
            }
            try await firebase.erase(again)
            owner = nil
            await leave()
        } catch {
            report(error)
        }
    }

    // MARK: Thư

    private static let resetSent = "Nếu email này có tài khoản, thư đặt lại mật khẩu sẽ tới trong vài phút. Xem cả thư rác."

    func resetPassword(_ email: String) async {
        guard let firebase, status != .working else { return }
        begin()
        do {
            try await firebase.mailReset(email)
        } catch CloudError.refused(_, let reason) where !["INVALID_EMAIL", "OPERATION_NOT_ALLOWED", "PASSWORD_LOGIN_DISABLED"].contains(reason) {
            // Báo như khi gửi được, để không ai dò được email nào đã đăng ký.
        } catch {
            report(error)
            return
        }
        (status, notice) = (.idle, Self.resetSent)
    }

    func resendVerification() async {
        guard let firebase, let account, status != .working else { return }
        begin()
        do {
            try await firebase.mailVerification(account)
            (status, notice) = (.idle, "Đã gửi lại thư xác minh.")
        } catch {
            report(error)
        }
    }

    /// Hỏi lại máy chủ vì người học bấm liên kết xác minh ở ngoài app. Không hỏi được thì giữ nguyên.
    func checkVerified() async {
        guard let firebase, let account, account.usesPassword, let done = try? await firebase.verified(account) else { return }
        unverified = !done
    }

    func clearMessages() { (problem, notice) = ("", "") }

    private func begin() {
        clearMessages()
        status = .working
    }

    private func report(_ error: Error) {
        (status, problem) = (.idle, explain(error))
    }

    private func explain(_ error: Error) -> String {
        switch error {
        case CloudError.cancelled, is CancellationError: ""
        case CoreError.message(let text): text
        case CloudError.offline where locked: "Cần mạng cho lần đăng nhập đầu tiên. Sau đó bạn học không cần mạng."
        case CloudError.offline: "Chưa kết nối được. Bạn kiểm tra mạng rồi thử lại nhé."
        case CloudError.refused(let code, let reason): Self.advice(reason) ?? "Máy chủ chưa nhận (mã \(code)). Bạn thử lại sau nhé."
        default: "Chưa làm được. Bạn thử lại nhé."
        }
    }

    private static func advice(_ reason: String) -> String? {
        switch reason {
        case "EMAIL_EXISTS": "Email này đã có tài khoản. Bạn thử đăng nhập, hoặc tiếp tục với Google."
        case "INVALID_LOGIN_CREDENTIALS", "EMAIL_NOT_FOUND", "INVALID_PASSWORD": "Email hoặc mật khẩu chưa đúng."
        case "WEAK_PASSWORD", "PASSWORD_DOES_NOT_MEET_REQUIREMENTS": "Mật khẩu này dễ đoán quá. Bạn chọn mật khẩu dài hơn nhé."
        case "INVALID_EMAIL": "Email chưa đúng. Bạn xem lại giúp nhé."
        case "TOO_MANY_ATTEMPTS_TRY_LATER": "Bạn đã thử nhiều lần. Đợi vài phút rồi thử lại nhé."
        case "USER_DISABLED": "Tài khoản này đã bị khóa."
        case "OPERATION_NOT_ALLOWED", "PASSWORD_LOGIN_DISABLED": "App chưa bật đăng ký bằng email. Bạn tạm dùng Google nhé."
        default: nil
        }
    }

    private func link(_ new: Account) {
        if owner != new.uid { remember(nil) }
        owner = new.uid
        account = new
        (expired, unverified) = (false, false)
        AccountVault.save(new)
        (failures, retryAt) = (0, .distantPast)
    }

    private func leave() async {
        soon?.cancel()
        account = nil
        (expired, unverified) = (false, false)
        (copies, shelf) = ([], .loading)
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
            // Vẫn giữ trạng thái đang làm, để không ai xóa tài khoản giữa lúc bản sao lưu đang được ghi.
            await backUpToday(firebase, account)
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
            expire()
            status = .idle
            return
        case CoreError.message(let text):
            status = .failed(text)
        case CloudError.offline:
            status = .failed("Chưa kết nối được. App sẽ tự thử lại, bạn vẫn học bình thường.")
        case CloudError.refused(413, _):
            status = .failed("Tiến độ quá lớn nên chưa gửi được. Bạn lưu ra tệp để giữ an toàn nhé.")
        case CloudError.refused(let code, _):
            status = .failed("Máy chủ chưa nhận (mã \(code)). App sẽ tự thử lại, bạn vẫn học bình thường.")
        default:
            status = .failed("Chưa đồng bộ được. App sẽ tự thử lại, bạn vẫn học bình thường.")
        }
        failures += 1
        retryAt = .now.addingTimeInterval(min(Self.longestWait, 60 * pow(2, Double(min(failures, 10) - 1))))
    }

    /// Phiên không còn dùng được. Đặt `expired` trước để màn đăng nhập bắt buộc không kịp hiện.
    private func expire() {
        expired = true
        account = nil
        AccountVault.save(nil)
    }

    // MARK: Sao lưu

    /// Mỗi ngày một bản. Lỗi thì bỏ qua, lần đồng bộ sau thử lại.
    private func backUpToday(_ firebase: Firebase, _ account: Account) async {
        let key = Self.backupKey + account.uid
        let day = Date.now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        guard Self.learning, UserDefaults.standard.string(forKey: key) != day else { return }
        guard (try? await put(.today(), firebase, account)) != nil else { return }
        UserDefaults.standard.set(day, forKey: key)
    }

    private func put(_ slot: BackupSlot, _ firebase: Firebase, _ account: Account) async throws {
        try await firebase.save(try await Self.core("backup", nil).body, in: slot, account)
    }

    /// Trả về lời báo lỗi, trống khi đã lưu.
    func backUp(_ slot: BackupSlot) async -> String? {
        await alone { try await self.put(slot, $0, $1) }
    }

    func loadCopies() async {
        #if DEBUG
        guard !posed else { return }
        #endif
        guard let firebase, let account else { return }
        shelf = .loading
        do {
            let found = try await firebase.copies(account)
            guard self.account?.uid == account.uid else { return }
            (copies, shelf) = (found.sorted { $0.at > $1.at }, .ready)
        } catch is CancellationError {
            return
        } catch {
            shelf = .failed(complaint(error))
        }
    }

    /// Gộp một bản vào tiến độ trên máy rồi đồng bộ. Trả về lời báo lỗi, trống khi khôi phục được.
    func restore(_ copy: SavedCopy) async -> String? {
        let problem = await alone { _ = try await Self.core("restore", try await $0.load(copy.slot, $1)) }
        guard problem == nil else { return problem }
        changed()
        await sync(force: true)
        return nil
    }

    /// Chạy một việc sao lưu khi không có việc nào khác đang dùng tài khoản. Không đụng tới lịch đồng bộ.
    private func alone(_ work: (Firebase, Account) async throws -> Void) async -> String? {
        for _ in 0..<Self.patience where status == .working { try? await Task.sleep(for: .milliseconds(250)) }
        guard let firebase, let account, owner == account.uid else { return "Bạn cần đăng nhập lại để dùng sao lưu trên tài khoản." }
        guard status != .working else { return "App đang đồng bộ. Bạn đợi ít giây rồi thử lại nhé." }
        let before = status
        status = .working
        defer { status = before }
        do {
            try await work(firebase, account)
            return nil
        } catch {
            return complaint(error)
        }
    }

    private func complaint(_ error: Error) -> String {
        switch error {
        case CloudError.signedOut:
            expire()
            return "Phiên đăng nhập đã hết hạn. Bạn đăng nhập lại rồi thử nhé."
        case CoreError.message(let text): return text
        case CloudError.offline: return "Chưa kết nối được. Bạn kiểm tra mạng rồi thử lại nhé."
        case CloudError.refused(403, _): return "Máy chủ chưa cho phép sao lưu. Người quản lý app cần cập nhật quy tắc."
        case CloudError.refused(404, _): return "Bản này không còn trên tài khoản."
        case CloudError.refused(413, _): return "Tiến độ quá lớn nên chưa sao lưu được. Bạn lưu ra tệp để giữ an toàn nhé."
        default: return "Chưa làm được. Bạn thử lại nhé."
        }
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
