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
        completion(moments(count: 1).first ?? placeholder(in: context))
    }

    /// 72 lượt là 6 giờ. Hết lịch thì iOS gọi lại, không cần mở app.
    func getTimeline(in context: Context, completion: @escaping (Timeline<Moment>) -> Void) {
        let list = moments(count: 72)
        completion(Timeline(entries: list.isEmpty ? [placeholder(in: context)] : list, policy: .atEnd))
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
                    LargeCard(entry: entry)
                }
            } else {
                Text("Mở app Từ vựng để chọn chủ đề.")
                    .font(family == .accessoryRectangular ? .caption : .body)
                    .foregroundStyle(.white)
            }
        }
        .widgetURL(moment.entry.flatMap { URL(string: "vocabwidget://card/\($0.card.id)") })
        .containerBackground(for: .widget) {
            if family == .accessoryRectangular { Color.clear } else { NightSky(stars: 0.35) }
        }
    }
}

struct VocabWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "VocabWidget", provider: Provider()) { VocabWidgetView(moment: $0) }
            .configurationDisplayName("Từ vựng")
            .description("Cụm từ hôm nay, đổi mỗi 5 phút.")
            .supportedFamilies([.systemLarge, .accessoryRectangular])
    }
}

struct ModeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ModeWidget", provider: Provider()) { moment in
            RoundSwitch(quiz: moment.quizMode).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Đủ / Hỏi")
        .description("Công tắc đổi chế độ widget từ vựng.")
        .supportedFamilies([.accessoryCircular])
    }
}

@main
struct VocabWidgets: WidgetBundle {
    var body: some Widget {
        VocabWidget()
        ModeWidget()
    }
}
