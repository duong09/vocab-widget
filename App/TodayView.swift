import SwiftUI

/// Số cụm có thể chọn cho một ngày.
let goals = [3, 5, 10, 15]

struct TodayView: View {
    @EnvironmentObject private var model: Model
    @State private var pick = 5
    @State private var lesson: Card?
    @State private var review: Card?
    @State var repick = false

    private var t: Today { model.today }
    private var picking: Bool { !t.goalChosen || repick }
    private var nextCard: Card? { t.new.first { $0.rank == 0 } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    hero
                    if picking {
                        Button(t.goalChosen ? "Đổi thành \(pick) cụm" : "Học \(pick) cụm hôm nay") {
                            model.change("goal", ["n": pick])
                            repick = false
                        }
                        .buttonStyle(GoldButton())
                        if t.goalChosen {
                            Text("Cụm bạn đã thuộc hôm nay vẫn được giữ.").font(.system(size: 14)).foregroundStyle(Color.mist)
                        }
                    } else if let c = nextCard {
                        Button("Học cụm tiếp theo") { lesson = c }.buttonStyle(GoldButton())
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
                    if !picking { list }
                    Text(footer).font(.system(size: 14)).foregroundStyle(Color(hex: 0xB4C0D2))
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .foregroundStyle(Color.cream)
            .night()
            .navigationDestination(for: Card.self) { CardView(card: $0) }
        }
        .fullScreenCover(item: $lesson, onDismiss: model.reload) { LessonView(card: $0) }
        .fullScreenCover(item: $review, onDismiss: model.reload) { MilestoneView(card: $0) }
    }

    private var footer: String {
        t.goalChosen
            ? "Widget đang lặp \(t.goal) cụm hôm nay và \(t.oldCount) cụm đã thuộc, mỗi \(t.minutes) phút một cụm."
            : "Nếu hôm nay bạn không chọn, widget vẫn tự lặp 10 cụm mới và \(t.oldCount) cụm đã thuộc."
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Hôm nay").font(.system(size: 14, weight: .medium)).foregroundStyle(Color.mist)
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
                .font(.title(32)).foregroundStyle(.white)
            Spacer(minLength: 12)
            if picking { picker } else { lamps }
        }
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: 232, alignment: .leading)
        .background { NightSky(stars: 0.5).clipShape(.rect(cornerRadius: 32)) }
        .overlay(RoundedRectangle(cornerRadius: 32).strokeBorder(Color(hex: 0x3A5E94), lineWidth: 1.5))
    }

    private var picker: some View {
        HStack(spacing: 8) {
            ForEach(goals, id: \.self) { n in
                let on = n == pick
                Button { pick = n } label: {
                    Text("\(n)").font(.system(size: 24, weight: .bold)).foregroundStyle(on ? Color.ink : .cream)
                        .frame(maxWidth: .infinity).frame(height: 60)
                        .background(on ? Color.gold : Color(hex: 0x14253F), in: .rect(cornerRadius: 20))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20).strokeBorder(Color(hex: on ? 0xF9CB6D : 0x46638D), lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    /// Mỗi đèn sáng là một cụm đã thuộc hôm nay.
    private var lamps: some View {
        let size: CGFloat = t.goal <= 5 ? 40 : t.goal <= 10 ? 24 : 16
        return HStack {
            ForEach(0..<t.goal, id: \.self) { i in
                let on = i < t.done
                Circle().fill(on ? Color.gold : Color(hex: 0x13294A))
                    .overlay(Circle().strokeBorder(Color(hex: on ? 0xFFE3A3 : 0x7F90AC), lineWidth: 2))
                    .frame(width: size, height: size)
                    .shadow(color: on ? Color(hex: 0xF9CB6D).opacity(0.7) : .clear, radius: 12)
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
                if c.id != t.new.last?.id { Divider().overlay(Color(hex: 0x23416A)) }
            }
        }
        .panel()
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
                    ForEach(1..<5) { i in
                        Circle().fill(i < card.rank || card.rank == 5 ? Color.gold : Color(hex: 0x2A3F63)).frame(width: 8, height: 8)
                    }
                }
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.gold)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12).contentShape(.rect)
    }
}
