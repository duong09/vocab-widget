import ActivityKit
import SwiftUI
import WidgetKit

struct Moment: TimelineEntry {
    let date: Date
    let entry: Entry?
    let quizMode: Bool
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Moment {
        Moment(date: .now, entry: nil, quizMode: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (Moment) -> Void) {
        completion((BoardNote.current.map(held) ?? moments(count: 1)).first ?? placeholder(in: context))
    }

    /// 72 lượt là 6 giờ. Hết lịch thì iOS gọi lại, không cần mở app.
    /// Đang có khung to thì chỉ hiện những cụm khung giữ. App làm mới khung thì widget được gọi lại.
    func getTimeline(in context: Context, completion: @escaping (Timeline<Moment>) -> Void) {
        if let note = BoardNote.current {
            completion(Timeline(entries: held(note), policy: .after(note.until)))
            return
        }
        let list = moments(count: 72)
        completion(Timeline(entries: list.isEmpty ? [placeholder(in: context)] : list, policy: .atEnd))
    }

    private func held(_ note: BoardNote) -> [Moment] {
        note.entries(from: .now).map { Moment(date: Date(timeIntervalSince1970: $0.start), entry: $0, quizMode: $0.quizMode) }
    }

    private func moments(count: Int) -> [Moment] {
        guard let t: Timetable = Core.call("timeline", ["count": count]), t.onboarded else { return [] }
        return t.entries.map { Moment(date: Date(timeIntervalSince1970: $0.start), entry: $0, quizMode: t.quizMode) }
    }
}

struct VocabWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let moment: Moment

    var body: some View {
        Group {
            if let entry = moment.entry {
                if family == .accessoryRectangular {
                    LockCard(entry: entry)
                } else {
                    HomeCard(entry: entry, compact: family == .systemMedium).padding(family == .systemMedium ? 12 : 16)
                }
            } else {
                Text("Mở app Sumhy để chọn chủ đề.")
                    .font(family == .accessoryRectangular ? .caption : .body)
                    .foregroundStyle(Color.snow)
            }
        }
        .themed()
        .widgetURL(moment.entry.flatMap { URL(string: "sumhy://card/\($0.card.id)") })
        .containerBackground(for: .widget) {
            if family == .accessoryRectangular { Color.clear } else { NightSky().themed() }
        }
    }
}

struct VocabWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "VocabWidget", provider: Provider()) { VocabWidgetView(moment: $0) }
            .configurationDisplayName("Sumhy")
            .description("Cụm từ hôm nay, tự đổi trong ngày.")
            .supportedFamilies([.systemLarge, .systemMedium, .accessoryRectangular])
            // Bỏ lề mặc định để nội dung dùng hết khung.
            .contentMarginsDisabled()
    }
}

struct ModeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ModeWidget", provider: Provider()) { moment in
            RoundSwitch(quiz: moment.quizMode).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Công tắc hỏi")
        .description("Bật thì widget hỏi trước, tắt thì hiện đủ.")
        .supportedFamilies([.accessoryCircular])
    }
}

/// Khung to ở Màn hình khóa, cùng nội dung với widget cỡ vừa. iOS cắt phần cao hơn 160 điểm.
struct LockBoard: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BoardAttributes.self) { context in
            let entry = shown(context)
            HomeCard(entry: entry, compact: true, board: true)
                .padding(.horizontal, 12).padding(.vertical, 10).frame(height: 160)
                .background { BoardSky() }
                // Khung nằm trên Màn hình khóa, để tối cho khỏi chói và khớp chế độ luôn bật.
                .environment(\.colorScheme, .dark)
                .activityBackgroundTint(Color.deep)
                .widgetURL(link(entry))
        } dynamicIsland: { context in
            let entry = shown(context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.card.text).font(.title(24)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                        Text(entry.asking ? "Nghĩa là gì?" : entry.card.vi)
                            .font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.glow).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                Image(systemName: "moon.stars.fill").foregroundStyle(Color.glow)
            } compactTrailing: {
                EmptyView()
            } minimal: {
                Image(systemName: "moon.stars.fill").foregroundStyle(Color.glow)
            }
            .widgetURL(link(entry))
        }
    }

    private func shown(_ c: ActivityViewContext<BoardAttributes>) -> Entry {
        c.isStale ? c.state.later ?? c.state.now : c.state.now
    }

    private func link(_ e: Entry) -> URL? { URL(string: "sumhy://card/\(e.card.id)") }
}

@main
struct VocabWidgets: WidgetBundle {
    var body: some Widget {
        VocabWidget()
        ModeWidget()
        LockBoard()
    }
}
