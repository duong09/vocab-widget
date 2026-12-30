import ActivityKit
import AppIntents
import Foundation

extension Notification.Name {
    static let vocabChanged = Notification.Name("vocabChanged")
}

/// App gắn việc làm mới khung to ở Màn hình khóa và widget vào đây. Nút bấm chạy trong tiến trình của app nên gọi được.
enum Board {
    @MainActor static var changed: (() async -> Void)?
}

private func refresh() async {
    await Board.changed?()
    await MainActor.run { NotificationCenter.default.post(name: .vocabChanged, object: nil) }
}

/// Chọn một đáp án ngay trên widget.
struct AnswerIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Chọn đáp án"
    static var isDiscoverable = false

    @Parameter(title: "Cụm") var card: String
    @Parameter(title: "Đáp án") var choice: String

    init() {}
    init(card: String, choice: String) {
        self.card = card
        self.choice = choice
    }

    func perform() async throws -> some IntentResult {
        Core.run("answer", ["id": card, "choice": choice, "widget": true])
        await refresh()
        return .result()
    }
}

/// Sang câu tiếp, không đợi 5 phút.
struct NextIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Câu tiếp"
    static var isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        Core.run("next")
        await refresh()
        return .result()
    }
}

/// Đổi giữa "Hiện đủ" và "Kiểm tra trước".
struct ModeIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Đổi chế độ widget"
    static var isDiscoverable = false

    @Parameter(title: "Kiểm tra trước") var quiz: Bool

    init() {}
    init(quiz: Bool) { self.quiz = quiz }

    func perform() async throws -> some IntentResult {
        Core.run("mode", ["quiz": quiz])
        await refresh()
        return .result()
    }
}

/// Khung to ở Màn hình khóa: cụm đang hiện và cụm kế tiếp, để tự đổi được một lần khi app không chạy.
struct BoardAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var now: Entry
        var later: Entry?
    }

    let started: Date
}

/// Nội dung khung to đang giữ, ghi ra cho widget hiện y như vậy. Khung không tự đổi quá hai cụm khi app không chạy,
/// nên widget chờ theo khung, nếu không hai nơi sẽ lệch nhau.
struct BoardNote: Codable {
    let state: BoardAttributes.ContentState
    /// Quá giờ này khung chắc chắn đã biến mất, widget tự đổi cụm trở lại.
    let until: Date

    private static var file: URL { SharedFolder.place.url.appending(path: "board.json") }

    static var current: BoardNote? {
        guard let data = try? Data(contentsOf: file), let note = try? JSONDecoder().decode(BoardNote.self, from: data) else { return nil }
        return note.until > .now ? note : nil
    }

    /// Không ghi được thì bỏ hẳn tệp cũ, để widget không đứng ở một cụm đã qua.
    static func save(_ note: BoardNote?) {
        if let note, let data = try? JSONEncoder().encode(note), (try? data.write(to: file, options: .atomic)) != nil { return }
        try? FileManager.default.removeItem(at: file)
    }

    /// Những cụm khung hiện từ lúc `date` trở đi.
    func entries(from date: Date) -> [Entry] {
        guard let later = state.later else { return [state.now] }
        return later.start > date.timeIntervalSince1970 ? [state.now, later] : [later]
    }
}
