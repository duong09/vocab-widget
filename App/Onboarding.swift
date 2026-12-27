import SwiftUI

struct Topic: Identifiable {
    let id, name: String
}

/// Chủ đề có nội dung trong bản này.
let examTopics = [
    Topic(id: "vstep", name: "VSTEP"), Topic(id: "ielts", name: "IELTS"), Topic(id: "toeic", name: "TOEIC"),
    Topic(id: "hard", name: "Từ và cụm khó"),
]
let baseTopics = [Topic(id: "core", name: "Từ nền thông dụng"), Topic(id: "acad", name: "Từ học thuật")]
let kidTopics = [
    Topic(id: "kid_daily", name: "Sinh hoạt cùng con"), Topic(id: "kid_play", name: "Chơi, đọc sách"),
    Topic(id: "kid_praise", name: "Khen, động viên"), Topic(id: "kid_rules", name: "Dặn dò, giới hạn"),
    Topic(id: "kid_bed", name: "Giờ đi ngủ"),
]
let fieldTopics = [
    Topic(id: "edu", name: "Giáo dục"), Topic(id: "med", name: "Y khoa"), Topic(id: "tech", name: "Công nghệ"),
    Topic(id: "psy", name: "Tâm lý học"), Topic(id: "pol", name: "Chính trị"),
]
let talkTopics = [Topic(id: "life", name: "Giao tiếp hằng ngày"), Topic(id: "work", name: "Giao tiếp văn phòng")]
let youngTopics = [Topic(id: "young", name: "Từ vựng cho trẻ")]
let allTopics = examTopics + baseTopics + talkTopics + fieldTopics + youngTopics + kidTopics

/// Danh mục trong Kho cụm từ. Các chủ đề nói chuyện với con gộp thành một.
let categories = [Topic(id: "own", name: "Từ của tôi")] + youngTopics + baseTopics + examTopics + fieldTopics + talkTopics + [Topic(id: "kid", name: "Đồng hành cùng con")]

extension Card {
    func belongs(to category: String) -> Bool {
        topic.split(separator: ",").contains { $0 == category || $0.hasPrefix(category + "_") }
    }
    var categoryNames: String { categories.filter { belongs(to: $0.id) }.map(\.name).joined(separator: ", ") }
}

private let soon = ["TOEFL", "Du lịch", "Phỏng vấn, CV", "Email", "Viết luận"]
private let levels = [
    ("A1", "Mới bắt đầu"), ("A2", "Biết một vài từ cơ bản"), ("B1", "Giao tiếp hằng ngày khá tốt"),
    ("B2", "Thảo luận nhiều chủ đề"), ("C1", "Thành thạo, trôi chảy"),
]

/// Chọn trình độ rồi chọn chủ đề. Dùng cho lần đầu mở app và khi đổi trong Cài đặt.
struct Onboarding: View {
    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State var page = 0
    @State private var level = "B1"
    @State private var topics: Set<String> = Set(allTopics.map(\.id))

    var body: some View {
        VStack(spacing: 20) {
            HStack(spacing: 8) {
                ForEach(0..<2) { i in
                    Capsule().fill(i <= page ? Color.gold : Color(hex: 0x2A3850)).frame(height: 6)
                }
            }
            if page == 0 { levelPage } else { topicPage }
            Button(page == 0 ? "Tiếp tục" : "Bắt đầu học") {
                if page == 0 {
                    page = 1
                } else {
                    model.change("profile", ["level": level, "topics": topics.sorted()])
                    dismiss()
                }
            }
            .buttonStyle(GoldButton())
            .disabled(page == 1 && topics.isEmpty)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.cream)
        .night()
        .onAppear {
            guard model.today.onboarded else { return }
            level = model.today.level
            topics = Set(model.today.topics)
        }
    }

    private var levelPage: some View {
        VStack(spacing: 12) {
            heading("Trình độ tiếng Anh\ncủa bạn ở mức nào?")
            ForEach(levels, id: \.0) { code, name in
                let on = code == level
                Button { level = code } label: {
                    HStack(spacing: 12) {
                        Text(code).font(.system(size: 14, weight: .bold)).foregroundStyle(Color.gold)
                            .frame(width: 50, height: 36)
                            .background(Color(hex: 0x10192A), in: .rect(cornerRadius: 12))
                        Text(name).font(.system(size: 16, weight: .semibold))
                        Spacer()
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 22))
                            .foregroundStyle(on ? Color.gold : .mist)
                    }
                    .padding(.horizontal, 16).frame(height: 66)
                    .background(Color(hex: 0x182536), in: .rect(cornerRadius: 18))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18)
                            .strokeBorder(on ? Color.gold : Color(hex: 0x3B4A60), lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
    }

    private var topicPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                heading("Bạn học để làm gì?").frame(maxWidth: .infinity)
                group("Luyện thi", examTopics)
                group("Từ nền", baseTopics)
                group("Giao tiếp", talkTopics)
                group("Chuyên ngành", fieldTopics)
                group("Cho trẻ học", youngTopics)
                group("Đồng hành cùng con", kidTopics)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Sắp có").font(.system(size: 16, weight: .bold)).foregroundStyle(Color.mist)
                    Flow(gap: 8) {
                        ForEach(soon, id: \.self) { name in
                            Text(name).font(.system(size: 14, weight: .medium)).foregroundStyle(Color(hex: 0xA9B6C9))
                                .padding(.horizontal, 12).frame(height: 38)
                                .overlay(
                                    Capsule().strokeBorder(
                                        Color(hex: 0x46638D), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                        }
                    }
                }
                .padding(.horizontal, 4)
            }
        }
        .scrollIndicators(.hidden)
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.system(size: 27, weight: .bold)).multilineTextAlignment(.center)
            .padding(.vertical, 8)
    }

    private func group(_ name: String, _ list: [Topic]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(name).font(.system(size: 16, weight: .bold))
            Flow(gap: 8) {
                ForEach(list) { t in
                    let on = topics.contains(t.id)
                    Button { if on { topics.remove(t.id) } else { topics.insert(t.id) } } label: { Chip(text: t.name, on: on) }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .panel()
    }
}
