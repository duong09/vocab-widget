import ActivityKit
import AppIntents
import BackgroundTasks
import Foundation
import WidgetKit

/// Bật, làm mới và tắt khung to ở Màn hình khóa. iOS tự tắt khung sau 8 giờ nên khung cũ được thay khi có dịp.
extension Board {
    static let task = "vn.sumhy.board"

    static var on: Bool {
        get { UserDefaults.standard.object(forKey: "board") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "board") }
    }

    static var allowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    /// Làm mới khung rồi tới widget. `start` là false khi chạy nền, lúc đó iOS không cho bật khung mới.
    @MainActor static func refresh(start: Bool) async {
        let live = Activity<BoardAttributes>.activities
        guard on, let content = content() else {
            hold(nil)
            await end(live)
            return
        }
        let running = live.first { $0.activityState == .active || $0.activityState == .stale }
        let old = running.map { $0.attributes.started.timeIntervalSinceNow <= -4 * 3600 } ?? true
        if start, old, (try? Activity.request(attributes: BoardAttributes(started: .now), content: content)) != nil {
            hold(content.state, since: .now)
            await end(live)
        } else if let running {
            hold(content.state, since: running.attributes.started)
            await running.update(content)
        } else {
            // Khung đã hết 8 giờ thì không đổi nội dung được nữa, để lại là lệch với widget.
            hold(nil)
            await end(live)
        }
        schedule()
    }

    private static func end(_ live: [Activity<BoardAttributes>]) async {
        for a in live { await a.end(nil, dismissalPolicy: .immediate) }
    }

    /// Ghi cụm của khung cho widget rồi gọi widget vẽ lại. Phải xong trước lần `await` đầu tiên,
    /// để hai lần làm mới sát nhau không ghi ngược thứ tự.
    private static func hold(_ state: BoardAttributes.ContentState?, since started: Date = .now) {
        // Khung chạy 8 giờ, sau đó iOS có thể để nằm lại thêm 4 giờ.
        BoardNote.save(state.map { BoardNote(state: $0, until: started.addingTimeInterval(12 * 3600)) })
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func content() -> ActivityContent<BoardAttributes.ContentState>? {
        guard let t: Timetable = Core.call("timeline", ["count": 2]), t.onboarded, let now = t.entries.first else { return nil }
        var state = BoardAttributes.ContentState(now: now, later: t.entries.dropFirst().first)
        // iOS từ chối nội dung quá 4 KB.
        if let size = try? JSONEncoder().encode(state).count, size > 3800 { state.later = nil }
        return ActivityContent(state: state, staleDate: state.later.map { Date(timeIntervalSince1970: $0.start) })
    }

    /// Xin iOS cho chạy nền để đổi cụm. iOS quyết định lúc nào, thường thưa hơn nhiều so với 5 phút.
    private static func schedule() {
        let r = BGAppRefreshTaskRequest(identifier: task)
        r.earliestBeginDate = Date(timeIntervalSinceNow: 5 * 60)
        try? BGTaskScheduler.shared.submit(r)
    }
}

/// Để tự bật khung mỗi sáng bằng Tự động hóa trong app Phím tắt, không cần mở app.
struct BoardIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Hiện khung từ vựng ở Màn hình khóa"

    init() {}

    func perform() async throws -> some IntentResult {
        Board.on = true
        await Board.refresh(start: true)
        return .result()
    }
}
