import SwiftUI
import WidgetKit

// Spike IDEA-002: 5 từ cố định, đổi mỗi 5 phút, không cần mạng và không cần App Groups.
struct Word {
    let term: String
    let kind: String
    let meaning: String
    let example: String

    static let all = [
        Word(term: "curious", kind: "tt.", meaning: "tò mò", example: "She is curious about the sea."),
        Word(term: "harvest", kind: "dt.", meaning: "vụ thu hoạch", example: "The harvest was good this year."),
        Word(term: "borrow", kind: "đgt.", meaning: "mượn", example: "Can I borrow your pen?"),
        Word(term: "gentle", kind: "tt.", meaning: "nhẹ nhàng", example: "He has a gentle voice."),
        Word(term: "journey", kind: "dt.", meaning: "chuyến đi", example: "The journey took two days.")
    ]
}

struct WordEntry: TimelineEntry {
    let date: Date
    let word: Word
}

struct WordProvider: TimelineProvider {
    private static let step: TimeInterval = 5 * 60
    private static let entryCount = 72

    func placeholder(in context: Context) -> WordEntry {
        Self.entry(slot: 0)
    }

    func getSnapshot(in context: Context, completion: @escaping (WordEntry) -> Void) {
        completion(Self.entry(slot: Self.currentSlot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WordEntry>) -> Void) {
        let first = Self.currentSlot()
        let entries = (0..<Self.entryCount).map { Self.entry(slot: first + $0) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private static func currentSlot() -> Int {
        Int(Date().timeIntervalSince1970 / step)
    }

    // Từ tính theo giờ, nên mọi widget hiện cùng một từ tại cùng một lúc.
    private static func entry(slot: Int) -> WordEntry {
        WordEntry(
            date: Date(timeIntervalSince1970: Double(slot) * step),
            word: Word.all[slot % Word.all.count]
        )
    }
}

struct WordView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WordEntry

    private let night = Color(red: 0.04, green: 0.10, blue: 0.20)
    private let gold = Color(red: 0.95, green: 0.70, blue: 0.36)

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .containerBackground(night, for: .widget)
    }

    @ViewBuilder
    private var content: some View {
        if family == .accessoryRectangular {
            VStack(alignment: .leading) {
                Text(entry.word.term).font(.headline)
                Text("(\(entry.word.kind)) \(entry.word.meaning)").font(.caption)
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.word.term).font(.title2.bold()).foregroundStyle(.white)
                Text("(\(entry.word.kind)) \(entry.word.meaning)").font(.subheadline).foregroundStyle(gold)
                Text(entry.word.example).font(.caption).foregroundStyle(.white.opacity(0.8))
                // Giờ của lần đổi gần nhất, để kiểm điều kiện "tự đổi từ".
                Text(entry.date, style: .time).font(.caption2).foregroundStyle(.white.opacity(0.5))
            }
        }
    }
}

@main
struct HelloWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HelloWidget", provider: WordProvider()) { entry in
            WordView(entry: entry)
        }
        .configurationDisplayName("Từ vựng")
        .description("Từ mới mỗi 5 phút (bản thử).")
        .supportedFamilies([.accessoryRectangular, .systemSmall, .systemMedium])
    }
}
