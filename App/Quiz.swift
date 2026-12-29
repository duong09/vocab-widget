import SwiftUI
import UserNotifications
import WidgetKit

/// Hỏi bằng thông báo. iOS chỉ cho nút trên khung và widget chạy khi máy đã mở khóa,
/// còn nút của thông báo thì chạy được khi máy đang khóa, nên trả lời không phải quét mặt.
actor Quiz {
    static let shared = Quiz()
    static let paces = [15, 30, 60, 120]

    private static let awake = 8..<22
    private static let prefix = "hoi-"

    static var on: Bool {
        get { UserDefaults.standard.bool(forKey: "quiz") }
        set { UserDefaults.standard.set(newValue, forKey: "quiz") }
    }

    /// Số phút giữa hai câu.
    static var pace: Int {
        get { UserDefaults.standard.object(forKey: "quizPace") as? Int ?? 30 }
        set { UserDefaults.standard.set(newValue, forKey: "quizPace") }
    }

    /// Cụm vừa trả lời, để câu kế tiếp là cụm khác.
    private static var last: String {
        get { UserDefaults.standard.string(forKey: "quizLast") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "quizLast") }
    }

    struct Question: Decodable {
        let at: Int
        let id, text, vi, ask, tail: String
        let options: [Choice]
    }

    private struct Questions: Decodable { let questions: [Question] }

    private let center = UNUserNotificationCenter.current()

    /// Xếp lại câu sắp hỏi theo tiến độ mới nhất. `opened` là người học vừa mở app, câu cũ trên Màn hình khóa được dọn đi.
    func refresh(opened: Bool = false) async {
        if opened { center.removeAllDeliveredNotifications() }
        await plan(result: nil, waiting: !opened)
    }

    func answer(card: String, text: String, vi: String, choice: String) async {
        let answer: Answer? = Core.call("answer", ["id": card, "choice": choice])
        Self.last = card
        center.removeAllDeliveredNotifications()
        await plan(result: answer.map { Self.line($0, "\(text): \(vi)") }, waiting: false)
    }

    /// Người học gạt câu hỏi đi: nghỉ đúng một nhịp rồi mới hỏi câu khác.
    func skip(card: String) async {
        Self.last = card
        await plan(result: nil, waiting: false)
    }

    /// Mỗi lúc chỉ có một câu: hoặc đang hiện, hoặc đang chờ tới giờ. Không trả lời thì không hỏi thêm.
    /// `result` là kết quả câu vừa trả lời, có thì hỏi tiếp ngay. `waiting` là phải chờ câu đang hiện được trả lời.
    private func plan(result: String?, waiting: Bool) async {
        let old = await center.notificationCategories()
        let shown = Set(await center.deliveredNotifications().map(\.request.content.categoryIdentifier))
        let pending = await center.pendingNotificationRequests().compactMap { Self.time($0.identifier) }.min()
        // Từ đây tới cuối không có await, nên hai lần gọi sát nhau không xen vào nhau.
        let now = Int(Date().timeIntervalSince1970)
        // Giữ giờ đã hẹn, nếu không mỗi lần làm mới lại đẩy câu hỏi ra xa.
        let latest = Self.daytime(now + Self.pace * 60)
        let next = pending.map { $0 > now && $0 < latest ? $0 : latest } ?? latest
        // Hôm nay hết cụm thì câu kế tiếp là sáng mai.
        let times = (result == nil ? [] : [now]) + [next, Self.morning(after: now)]
        let plan: Questions? = Self.on ? Core.call("ask_times", ["times": times, "last": Self.last]) : nil
        center.removeAllPendingNotificationRequests()

        guard let q = plan?.questions.first else {
            // Đã tắt hỏi thì câu đang hiện cũng phải biến mất.
            center.removeAllDeliveredNotifications()
            return
        }
        // Nút nằm trong nhóm của từng câu, nên phải giữ nhóm của câu đang hiện hoặc vừa gửi.
        let kept = old.filter { c in
            shown.contains(c.identifier) || Self.time(c.identifier).map { abs(now - $0) < 120 } ?? false
        }
        if waiting, shown.contains(where: { $0.hasPrefix(Self.prefix) }) { return }
        let fresh = Self.category(q)
        center.setNotificationCategories(kept.filter { $0.identifier != fresh.identifier }.union([fresh]))

        let chained = result != nil && q.at == now
        center.add(Self.request(q, result: chained ? result : nil, now: chained), withCompletionHandler: nil)
        // Hết cụm để hỏi thì vẫn báo kết quả câu cuối.
        if let result, !chained {
            let content = UNMutableNotificationContent()
            content.title = result
            content.body = "Hôm nay bạn đã trả lời đủ các cụm."
            center.add(UNNotificationRequest(identifier: "xong", content: content, trigger: nil), withCompletionHandler: nil)
        }
    }

    private static func line(_ a: Answer, _ phrase: String) -> String {
        guard a.correct else { return "✕ Chưa đúng. \(phrase)" }
        return a.advanced ? "✓ Đúng, lên mốc. \(phrase)" : "✓ Đúng. \(phrase)"
    }

    /// Giờ hỏi rơi vào ban đêm thì dời tới sáng.
    private static func daytime(_ at: Int) -> Int {
        let date = Date(timeIntervalSince1970: TimeInterval(at))
        return awake.contains(Calendar.current.component(.hour, from: date)) ? at : morning(after: at)
    }

    private static func morning(after at: Int) -> Int {
        let date = Date(timeIntervalSince1970: TimeInterval(at))
        let next = Calendar.current.nextDate(after: date, matching: DateComponents(hour: awake.lowerBound, minute: 0), matchingPolicy: .nextTime)
        return Int((next ?? date.addingTimeInterval(86_400)).timeIntervalSince1970)
    }

    private static func time(_ id: String) -> Int? {
        id.hasPrefix(prefix) ? Int(id.dropFirst(prefix.count)) : nil
    }

    private static func category(_ q: Question) -> UNNotificationCategory {
        // Không đặt authenticationRequired nên iOS chạy nút khi máy đang khóa.
        let actions = q.options.map { UNNotificationAction(identifier: "\(prefix)\(q.at)|\($0.id)", title: $0.text, options: []) }
        return UNNotificationCategory(identifier: "\(prefix)\(q.at)", actions: actions, intentIdentifiers: [], options: .customDismissAction)
    }

    private static func request(_ q: Question, result: String?, now: Bool) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = result ?? q.ask
        content.body = result == nil ? "\(q.tail) Nhấn giữ để chọn." : "Câu tiếp: \(q.ask), \(q.tail) Nhấn giữ để chọn."
        content.categoryIdentifier = "\(prefix)\(q.at)"
        content.userInfo = ["card": q.id, "text": q.text, "vi": q.vi]
        if !now { content.sound = .default }
        let wait = max(1, TimeInterval(q.at) - Date().timeIntervalSince1970)
        let trigger = now ? nil : UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false)
        return UNNotificationRequest(identifier: "\(prefix)\(q.at)", content: content, trigger: trigger)
    }
}

/// Nhận đáp án từ thông báo. iOS mở app chạy nền nên phải gắn ngay lúc app khởi động.
final class QuizDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = QuizDelegate()

    /// UIKit đòi gọi `done` trên luồng chính, nên không dùng bản async của hàm này.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        Task { @MainActor in
            await handle(response)
            done()
        }
    }

    @MainActor private func handle(_ response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        guard let card = info["card"] as? String else { return }
        // Bấm thẳng vào thông báo thì mở cụm trong app, giống bấm vào widget.
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            if let url = URL(string: "sumhy://card/\(card)") { await UIApplication.shared.open(url) }
            return
        }
        if response.actionIdentifier == UNNotificationDismissActionIdentifier {
            await Quiz.shared.skip(card: card)
            return
        }
        guard let choice = response.actionIdentifier.split(separator: "|", maxSplits: 1).last,
              response.actionIdentifier.contains("|") else { return }
        await Quiz.shared.answer(card: card, text: info["text"] as? String ?? "", vi: info["vi"] as? String ?? "", choice: String(choice))
        WidgetCenter.shared.reloadAllTimelines()
        await Board.refresh(start: false)
        NotificationCenter.default.post(name: .vocabChanged, object: nil)
    }
}

/// Bật tắt và chọn nhịp hỏi trong thẻ Widget.
struct QuizPanel: View {
    /// Đang ở chế độ Kiểm tra trước. Chế độ Hiện đủ thì không hỏi.
    let asking: Bool
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @State var on = Quiz.on
    @State private var pace = Quiz.pace
    @State private var denied = false
    @State private var hidden = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $on) { Text("Hỏi bằng thông báo").font(.system(size: 17, weight: .bold)) }.disabled(!asking)
            Text(asking
                ? "Trả lời ngay khi máy đang khóa, không cần quét mặt. Nhấn giữ thông báo rồi chọn đáp án, câu tiếp theo tự hiện. Mỗi lúc chỉ có một câu, bạn không trả lời thì app không hỏi thêm. Gạt đi là nghỉ một nhịp. App không tự hỏi từ 22 giờ đến 8 giờ."
                : "Chọn Kiểm tra trước ở trên thì mới bật được phần này. Ở chế độ Hiện đủ, app không gửi thông báo.")
                .font(.system(size: 14)).foregroundStyle(Color.mist)
            if on && asking {
                Text("Sau khi rời app hoặc gạt câu hỏi, hỏi lại sau").font(.system(size: 14, weight: .semibold))
                Picker("Nhịp hỏi", selection: $pace) {
                    ForEach(Quiz.paces, id: \.self) { Text($0 < 60 ? "\($0) phút" : "\($0 / 60) giờ").tag($0) }
                }
                .pickerStyle(.segmented)
                if denied {
                    warning("Sumhy chưa được phép gửi thông báo nên chưa hỏi được.")
                } else if hidden {
                    warning("iPhone đang ẩn nội dung thông báo khi khóa. Vào Hiện bản xem trước, chọn Luôn luôn để đọc được câu hỏi mà không cần quét mặt.")
                }
            }
        }
        .padding(16).panel()
        .onChange(of: on) { _, now in
            Quiz.on = now
            Task {
                if now { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
                await check()
                await Quiz.shared.refresh()
            }
        }
        .onChange(of: pace) { _, now in
            Quiz.pace = now
            Task { await Quiz.shared.refresh() }
        }
        .onChange(of: phase) { _, now in
            if now == .active { Task { await check() } }
        }
        .task { await check() }
    }

    private func warning(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text).font(.system(size: 14)).foregroundStyle(Color.bad)
            Button("Mở cài đặt thông báo") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            .buttonStyle(QuietButton())
        }
    }

    private func check() async {
        let s = await UNUserNotificationCenter.current().notificationSettings()
        denied = s.authorizationStatus == .denied
        hidden = s.showPreviewsSetting != .always
    }
}
