import Foundation

/// Thư mục mà app và widget cùng đọc được.
enum SharedFolder {
    /// `group` là nil khi máy không cho dùng App Groups: app và widget khi đó không thấy dữ liệu của nhau.
    static let place: (url: URL, group: String?) = {
        for id in candidates() {
            if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) {
                return (url, id)
            }
        }
        let url = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return (url, nil)
    }()

    /// iloader gắn thêm mã tài khoản vào tên nhóm, nên phải tìm tên lúc chạy, không ghi cứng.
    private static func candidates() -> [String] {
        var bundle = Bundle.main.bundleURL
        var id = Bundle.main.bundleIdentifier ?? ""
        var profiles = [bundle.appending(path: "embedded.mobileprovision")]
        if bundle.pathExtension == "appex" {
            bundle = bundle.deletingLastPathComponent().deletingLastPathComponent()
            profiles.append(bundle.appending(path: "embedded.mobileprovision"))
            if id.hasSuffix(".widget") { id.removeLast(".widget".count) }
        }
        return profiles.flatMap { groups(in: $0) } + ["group.\(id)"]
    }

    private static func groups(in profile: URL) -> [String] {
        guard let data = try? Data(contentsOf: profile),
              let text = String(data: data, encoding: .isoLatin1),
              let key = text.range(of: "com.apple.security.application-groups"),
              let end = text.range(of: "</array>", range: key.upperBound..<text.endIndex)
        else { return [] }
        return text[key.upperBound..<end.lowerBound]
            .components(separatedBy: "<string>").dropFirst()
            .compactMap { $0.components(separatedBy: "</string>").first }
    }
}

/// Gửi lệnh JSON cho lõi Rust và nhận kết quả.
enum Core {
    static func call<T: Decodable>(_ op: String, _ args: [String: Any] = [:]) -> T? {
        raw(op, args).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    /// Kết quả để nguyên dạng JSON, cho dữ liệu mà giao diện chỉ chuyển đi chứ không đọc.
    static func object(_ op: String, _ args: [String: Any] = [:]) -> [String: Any]? {
        raw(op, args).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }

    private static func raw(_ op: String, _ args: [String: Any]) -> Data? {
        var request = args
        request["op"] = op
        request["dir"] = SharedFolder.place.url.path(percentEncoded: false)
        request["now"] = Int(Date().timeIntervalSince1970)
        request["tz"] = TimeZone.current.secondsFromGMT()
        guard let data = try? JSONSerialization.data(withJSONObject: request),
              let text = String(data: data, encoding: .utf8),
              let raw = vocab_call(text)
        else { return nil }
        defer { vocab_free(raw) }
        return Data(String(cString: raw).utf8)
    }

    static func run(_ op: String, _ args: [String: Any] = [:]) {
        let _: Ignored? = call(op, args)
    }

    private struct Ignored: Decodable {}
}

struct Card: Codable, Identifiable, Hashable {
    let id, topic, kind, level, text, ipa, vi, en, example, exampleVi: String
    let rank: Int
    let due, passedToday: Bool
    let daysLeft, streak: Int
    /// Bốn mục sau để trống được, vì khung đang chạy từ bản cũ chưa có.
    var exampleNo: Int?
    var exampleCount: Int?
    /// Không có phiên âm nên không chấm phát âm được.
    var mute: Bool?
    /// Lời giải thích tiếng Việt của từ tự thêm.
    var hint: String?
    var exampleMute: Bool?
    /// Đang nằm trong "Bộ của tôi" của flashcard.
    var saved: Bool?
}

struct Choice: Codable, Identifiable, Hashable {
    let id, text: String
}

/// Thông tin hiện trên widget và cách trình bày.
struct Look: Codable, Hashable {
    var phrase = true, meaning = true, definition = true, example = true, ipa = true, kind = false
    var kind_at = "definition"
    var upper = false

    var dictionary: [String: Any] {
        let d = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(self))
        return d as? [String: Any] ?? [:]
    }

    /// Loại cụm viết gọn, đặt trước dòng `place`.
    func prefix(_ card: Card, at place: String) -> String { kind && kind_at == place ? "(\(card.kind)) " : "" }
    func cased(_ s: String) -> String { upper ? s.uppercased() : s }
}

struct Entry: Codable, Hashable {
    var home, lock: Look
    let start: TimeInterval
    var kind: String
    let card: Card
    let four, two: [Choice]
    let correct, advanced, quizMode: Bool
    let count, needed: Int
    /// Câu hỏi và phần đuôi. Để trống được, vì khung đang chạy từ bản cũ chưa có hai mục này.
    var ask: String?
    var tail: String?

    var question: String { ask ?? card.text }
    var ending: String { tail ?? "nghĩa là gì?" }
    var asking: Bool { kind == "ask" }
    var answered: Bool { kind == "result" }
    /// Bản luôn hiện nghĩa, cho khung to: iOS bắt mở khóa máy mới bấm được đáp án ở đó.
    var revealed: Entry {
        guard asking else { return self }
        var e = self
        e.kind = "full"
        return e
    }
    var note: String { answered ? (correct ? "✓ \(count)/\(needed)" : "✕ \(count)/\(needed)") : "" }
}

struct Timetable: Decodable {
    let entries: [Entry]
    let quizMode, onboarded: Bool
}

struct Today: Decodable {
    var home = Look()
    var lock = Look()
    var minutes = 5
    var onboarded = false
    var level = "B1"
    var topics: [String] = []
    var quizMode = false
    var goal = 10
    var goalChosen = false
    var done = 0
    var new: [Card] = []
    var due: [Card] = []
    var classes: [Int] = []
    var oldCount = 0
    /// Số cụm trong bộ Hay quên của flashcard.
    var weak = 0
    /// Trống khi chưa đo vốn từ.
    var vocab: VocabScore?
    /// Trống khi chưa lập lộ trình.
    var path: PathPlan?
}

/// Lộ trình riêng do lõi tính.
struct PathPlan: Decodable {
    let purpose: String
    /// `daily` là số cụm mới hôm nay, `planned` là số theo lộ trình khi người học không tự đổi.
    let minutes, daily, planned: Int
    let reason: String
    let due, left, total, known, lasting, finishIn: Int
    let recall, examIn: Int?
    let enough: Bool
}

/// Kết quả đo vốn từ gần nhất.
struct VocabScore: Decodable {
    struct Band: Decodable { let to, known: Int }
    struct Past: Decodable { let low, high: Int }
    let low, high, top, gaps, learned: Int
    let bands: [Band]
    let before: Past?

    static func range(_ low: Int, _ high: Int, _ top: Int) -> String {
        high >= top ? "trên \(low.formatted(vn)) từ" : "\(low.formatted(vn)) đến \(high.formatted(vn)) từ"
    }

    private static let vn = IntegerFormatStyle<Int>(locale: Locale(identifier: "vi_VN"))
    var text: String { Self.range(low, high, top) }
    var earlier: String? { before.map { Self.range($0.low, $0.high, top) } }
    static func number(_ n: Int) -> String { n.formatted(vn) }
}

struct Answer: Decodable {
    let correct, advanced: Bool
    let count: Int
}

/// Kết quả chấm phát âm.
struct Pronunciation: Decodable {
    struct Sound: Decodable { let ipa: String; let score: Int }
    /// Một đoạn chữ cùng điểm trong từ.
    struct Part: Decodable { let text: String; let score: Int }
    struct Word: Decodable { let text: String; let score: Int; let missed: Bool; let parts: [Part]; let sounds: [Sound] }
    let ok: Bool
    let score: Int
    let words: [Word]
    let problem: String
    /// Những từ cần sửa, nặng nhất trước, kèm cách sửa.
    struct Fix: Decodable, Hashable {
        let word, ipa: String
        let score: Int
        let tip: String
        /// Bạn đã đọc thành âm gì. Trống khi máy không đủ chắc.
        var said: String?
    }
    var fixes: [Fix]?
    /// Cách nhấn nhá so với giọng mẫu. Không ảnh hưởng tới điểm.
    struct Melody: Decodable {
        /// Một âm tiết. `you` và `sample` là độ cao của giọng, từ 0 tới 100.
        struct Beat: Decodable { let text: String; let word: Int; let strong: Bool; let you, sample: Int; let off: Bool }
        struct Tip: Decodable, Hashable { let kind, title, text: String }
        let note: String
        let beats: [Beat]
        let tips: [Tip]
    }
    /// Trống khi không so được, ví dụ bản ghi quá nhỏ.
    var melody: Melody?
    /// Có điều để người học xem trước khi đi tiếp.
    var advised: Bool { fixes?.isEmpty == false || melody?.tips.isEmpty == false }
    /// Điểm trước khi đổi sang thang 100, chỉ để kiểm tra.
    var raw: Double?
}

let rankNames = ["Chưa học", "Mới thuộc", "Nhớ sau 3 ngày", "Nhớ sau 1 tuần", "Nhớ sau 1 tháng", "Nhớ sau 3 tháng", "Nhớ sau 6 tháng", "Nhớ sau 1 năm"]
