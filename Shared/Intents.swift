import ActivityKit
import AppIntents
import WidgetKit

extension Notification.Name {
    static let vocabChanged = Notification.Name("vocabChanged")
}

/// App gắn việc làm mới khung to ở Màn hình khóa vào đây. Nút bấm chạy trong tiến trình của app nên gọi được.
enum Board {
    @MainActor static var changed: (() async -> Void)?
}

private func refresh() async {
    WidgetCenter.shared.reloadAllTimelines()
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
