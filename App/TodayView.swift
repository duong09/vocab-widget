import SwiftUI

/// Số cụm có thể chọn cho một ngày.
let goals = [3, 5, 10, 15]

struct TodayView: View {
    @EnvironmentObject private var model: Model
    @State private var pick = 5
    @State private var lesson: Lot?
    @State private var flashing = false
    @State private var review: Card?
    @State var repick = false
    @State private var adding = false
    @State private var reading = false
    @State private var page: ReadingPage?
    @State private var measuring = false
    @State private var planning = false
    @State private var joining = false
    @ObservedObject private var cloud = Cloud.shared

    private var t: Today { model.today }
    private var picking: Bool { !t.goalChosen || repick }
    /// Nhóm cụm học tiếp, tối đa ba cụm một lần.
    private var next: [Card] { Array(t.new.filter { $0.rank == 0 }.prefix(3)) }

    private struct Lot: Identifiable { let id = UUID(); let cards: [Card] }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TabHeader(title: "Hôm nay")
                content
            }
            .foregroundStyle(Color.cream)
            .night(1)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Card.self) { CardView(card: $0) }
        }
        .fullScreenCover(item: $lesson, onDismiss: model.reload) { LessonView(cards: $0.cards) }
        .fullScreenCover(isPresented: $flashing, onDismiss: model.reload) { FlashcardView() }
        .fullScreenCover(item: $review, onDismiss: model.reload) { MilestoneView(card: $0) }
        .fullScreenCover(isPresented: $adding, onDismiss: model.reload) { AddWord() }
        .fullScreenCover(isPresented: $reading, onDismiss: model.reload) { ReadingView() }
        .fullScreenCover(isPresented: $measuring, onDismiss: model.reload) { VocabTestView() }
        .fullScreenCover(isPresented: $planning, onDismiss: model.reload) {
            if t.path == nil { PathSetup() } else { PathView() }
        }
        .sheet(isPresented: $joining) {
            NavigationStack { SignInView().toolbar { Button("Đóng") { joining = false } } }
        }
        .onChange(of: cloud.account) { _, now in if now != nil { joining = false } }
        .onReceive(model.$today) { _ in page = Core.call("reading") }
    }

    private var content: some View {
        ScrollView {
            VStack(spacing: 16) {
                if cloud.expired {
                    Button { joining = true } label: {
                        row("Đăng nhập lại để tiếp tục đồng bộ", "exclamationmark.icloud.fill", "Tiến độ trên máy vẫn được lưu, bạn cứ học bình thường.")
                    }
                    .buttonStyle(.plain)
                }
                hero
                if picking {
                    Button(t.goalChosen ? "Đổi thành \(pick) cụm" : "Học \(pick) cụm hôm nay") {
                        model.change("goal", ["n": pick])
                        repick = false
                    }
                    .buttonStyle(GoldButton())
                    if t.goalChosen {
                        Text("Cụm bạn đã thuộc hôm nay vẫn được giữ.").font(.system(size: 14)).foregroundStyle(Color.mist).frosted()
                    }
                } else if !next.isEmpty {
                    Button("Học \(next.count) cụm tiếp theo") { lesson = Lot(cards: next) }.buttonStyle(GoldButton())
                } else {
                    Button("Học thêm cụm khác") {
                        pick = goals.first { $0 > t.goal } ?? 15
                        repick = true
                    }
                    .buttonStyle(GoldButton()).disabled(t.goal >= 15)
                }
                if !t.due.isEmpty {
                    Button { review = t.due.first } label: {
                        row("Đến hạn ôn lại", "\(t.due.count)", .gold).panel()
                    }
                    .buttonStyle(.plain)
                }
                Button { flashing = true } label: {
                    row("Flashcard", "rectangle.on.rectangle.angled", t.weak > 0 ? "\(t.new.count) thẻ hôm nay, \(t.weak) thẻ hay quên" : "\(t.new.count) thẻ hôm nay")
                }
                .buttonStyle(.plain)
                pathRow
                readingRow
                Button { adding = true } label: {
                    row("Thêm từ muốn học", "plus", "App viết nghĩa, phiên âm và câu ví dụ, học ngay hôm nay.")
                }
                .buttonStyle(.plain)
                if t.vocab == nil {
                    Button { measuring = true } label: {
                        row("Đo vốn từ", "chart.bar.fill", "Khoảng 3 phút. App tìm từ thông dụng bạn còn thiếu để dạy trước.")
                    }
                    .buttonStyle(.plain)
                }
                if !picking { list }
                Text(footer).font(.system(size: 14)).foregroundStyle(Color.haze)
                    .frame(maxWidth: .infinity, alignment: .leading).frosted()
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
    }

    private var pathRow: some View {
        Button { planning = true } label: {
            if let p = t.path {
                row("Lộ trình của tôi", "map.fill", "\(Purpose(rawValue: p.purpose)?.name ?? ""), \(p.minutes) phút mỗi ngày")
            } else {
                row("Lập lộ trình riêng", "map.fill", "Trả lời 3 câu. App tự chọn cụm và số cụm mỗi ngày cho bạn.")
            }
        }
        .buttonStyle(.plain)
    }

    private var readingRow: some View {
        let own = Reader.saved()
        return Button { reading = true } label: {
            row("Bài đọc hôm nay", own == nil && page?.done == true ? "checkmark.circle.fill" : "book.fill", own?.title ?? page?.reading?.title ?? "")
        }
        .buttonStyle(.plain)
    }

    /// Hàng có hình, tên và một dòng tả ngắn.
    private func row(_ name: String, _ icon: String, _ text: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.gold)
                .frame(width: 42, height: 42).background(Color.chip, in: .circle)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.system(size: 16, weight: .semibold))
                Text(text).font(.system(size: 14)).foregroundStyle(Color.mist).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.mist)
        }
        .padding(.horizontal, 16).padding(.vertical, 12).panel().contentShape(.rect)
    }

    private var footer: String {
        t.goalChosen
            ? "Widget đang lặp \(t.goal) cụm hôm nay và \(t.oldCount) cụm đã thuộc, mỗi \(t.minutes) phút một cụm."
            : "Nếu hôm nay bạn không chọn, widget vẫn tự lặp 10 cụm mới và \(t.oldCount) cụm đã thuộc."
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Mục tiêu hôm nay").font(.system(size: 14, weight: .medium)).foregroundStyle(Color.mist)
                Spacer()
                if t.goalChosen {
                    Button {
                        pick = t.goal
                        withAnimation(.snappy) { repick.toggle() }
                    } label: {
                        Label(repick ? "Giữ \(t.goal) cụm" : "Đổi mục tiêu", systemImage: repick ? "xmark" : "pencil")
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.gold)
                            .padding(.horizontal, 12).frame(minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain).padding(.trailing, -12).padding(.vertical, -12)
                }
            }
            Text(picking ? "Bạn muốn học\nmấy cụm?" : "\(t.done) trên \(t.goal) cụm\nđã thuộc")
                .font(.title(32)).foregroundStyle(Color.snow)
            Spacer(minLength: 12)
            if picking { picker } else { lamps }
        }
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: 232, alignment: .leading)
        .glass()
    }

    private var picker: some View {
        HStack(spacing: 8) {
            ForEach(goals, id: \.self) { n in
                let on = n == pick
                Button { pick = n } label: {
                    Text("\(n)").font(.system(size: 24, weight: .bold)).foregroundStyle(on ? Color.ink : .cream)
                        .frame(maxWidth: .infinity).frame(height: 60)
                        .contentShape(.rect)
                        .pane(in: RoundedRectangle(cornerRadius: 20), fill: on ? .glow : nil, edge: on ? .rim : nil)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    /// Mỗi đèn sáng là một cụm đã thuộc hôm nay.
    @ViewBuilder private var lamps: some View {
        // Thêm nhiều từ thì đèn không đủ chỗ, đổi sang một thanh.
        if t.goal > 20 {
            ProgressView(value: Double(min(t.done, t.goal)), total: Double(t.goal)).tint(.gold).frame(height: 48)
        } else {
            lampRow
        }
    }

    private var lampRow: some View {
        let size: CGFloat = t.goal <= 5 ? 40 : t.goal <= 10 ? 24 : t.goal <= 15 ? 16 : 11
        return HStack(spacing: t.goal > 15 ? 2 : nil) {
            ForEach(0..<t.goal, id: \.self) { i in
                let on = i < t.done
                Circle().fill(on ? Color.glow : Color.lamp)
                    .overlay(Circle().strokeBorder(on ? Color.halo : .dim, lineWidth: 2))
                    .frame(width: size, height: size)
                    .shadow(color: on ? Color.rim.opacity(0.7) : .clear, radius: 12)
                if i < t.goal - 1 { Spacer(minLength: 0) }
            }
        }
        .frame(height: 48)
        .accessibilityElement().accessibilityLabel("\(t.done) trên \(t.goal) đèn đã sáng")
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(t.new) { c in
                NavigationLink(value: c) { CardRow(card: c) }.buttonStyle(.plain)
                if c.id != t.new.last?.id { Divider().overlay(Color.rule) }
            }
        }
        .panel(dense: true)
    }

    private func row(_ name: String, _ value: String, _ color: Color) -> some View {
        HStack {
            Text(name).font(.system(size: 16, weight: .semibold))
            Spacer()
            Text(value).font(.system(size: 20, weight: .bold)).foregroundStyle(color)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.mist)
        }
        .padding(.horizontal, 20).frame(height: 60).contentShape(.rect)
    }
}

struct CardRow: View {
    let card: Card

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(card.text).font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.cream)
                // Nghĩa Anh là chính, nghĩa Việt nhỏ hơn ở dưới.
                Text(card.en).font(.system(size: 15)).foregroundStyle(Color.gold)
                Text(card.vi).font(.system(size: 13)).foregroundStyle(Color.mist)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if card.rank > 0 {
                HStack(spacing: 4) {
                    // Sáu mốc: 3 ngày, 1 tuần, 1 tháng, 3 tháng, 6 tháng, 1 năm.
                    ForEach(1..<7) { i in
                        Circle().fill(i < card.rank ? Color.gold : Color.track).frame(width: 7, height: 7)
                    }
                }
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.gold)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12).contentShape(.rect)
    }
}
