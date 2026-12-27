import SwiftUI

/// Thẻ cụm từ đầy đủ.
struct CardView: View {
    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State var card: Card
    @State private var lesson = false
    @State private var speaking = false
    @State private var writing = false
    @State private var draft: Edited?
    @State private var removing = false

    private struct Edited: Identifiable { let id = UUID(); let draft: Draft; let rewrite: Bool }
    private struct Own: Decodable { let id, text, vi, en, hint, kind: String; let samples: [Sample] }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                CardBody(card: card)
                if card.rank == 0 {
                    Button("Học cụm này") { lesson = true }.buttonStyle(GoldButton())
                } else {
                    Text(status).font(.system(size: 15)).foregroundStyle(Color.mist).multilineTextAlignment(.center)
                }
                if card.mute != true {
                    Button("Luyện phát âm cụm và câu ví dụ") { speaking = true }.buttonStyle(QuietButton())
                }
                Button("Tự đặt câu với cụm này") { writing = true }.buttonStyle(QuietButton())
                if card.topic == "own" {
                    if AI.ready {
                        Button { open(rewrite: true) } label: { Label("Viết lại cho dễ hiểu hơn", systemImage: "arrow.clockwise") }.buttonStyle(QuietButton())
                    }
                    HStack(spacing: 10) {
                        Button { open(rewrite: false) } label: { Label("Sửa", systemImage: "pencil").frame(maxWidth: .infinity) }
                        Button { removing = true } label: { Label("Xóa", systemImage: "trash").frame(maxWidth: .infinity).foregroundStyle(Color.bad) }
                    }
                    .buttonStyle(QuietButton())
                }
            }
            .padding(20)
        }
        .foregroundStyle(Color.cream)
        .night()
        .toolbarBackground(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $lesson) { LessonView(card: card) }
        .fullScreenCover(isPresented: $speaking) { SpeakPractice(card: card) }
        .fullScreenCover(isPresented: $writing) { SentenceView(card: card) }
        .fullScreenCover(item: $draft, onDismiss: { if let c = model.card(card.id) { card = c } }) { AddWord(draft: $0.draft, auto: $0.rewrite, form: !$0.rewrite) }
        .confirmationDialog("Xóa “\(card.text)” khỏi từ của bạn? Không khôi phục được.", isPresented: $removing, titleVisibility: .visible) {
            Button("Xóa từ này", role: .destructive) {
                model.change("own_remove", ["id": card.id])
                dismiss()
            }
        }
    }

    private func open(rewrite: Bool) {
        guard let o: Own = Core.call("own", ["id": card.id]) else { return }
        draft = Edited(draft: Draft(id: o.id, text: o.text, vi: o.vi, en: o.en, hint: o.hint, kind: o.kind, samples: o.samples), rewrite: rewrite)
    }

    private var status: String {
        let name = rankNames[min(card.rank, rankNames.count - 1)]
        if card.daysLeft < 0 { return name }
        return card.daysLeft == 0 ? "\(name). Đến hạn kiểm tra hôm nay." : "\(name). Kiểm tra lại sau \(card.daysLeft) ngày."
    }
}

/// Thẻ mở ra khi chạm vào widget.
struct CardSheet: View {
    let card: Card
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            CardView(card: card).toolbar { Button("Đóng") { dismiss() } }
        }
    }
}

/// Nghe mẫu và nghe chậm, chia đôi chiều ngang.
struct ListenButtons: View {
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            Button { Voice.say(text) } label: { Label("Nghe mẫu", systemImage: "speaker.wave.2.fill").frame(maxWidth: .infinity) }
            Button { Voice.say(text, slow: true) } label: { Label("Nghe chậm", systemImage: "tortoise.fill").frame(maxWidth: .infinity) }
        }
        .buttonStyle(QuietButton())
        .task(id: text) { await Voice.prepare(text) }
    }
}

struct CardBody: View {
    let card: Card

    var body: some View {
        VStack(spacing: 10) {
            Text(card.kind).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.mist)
            Text(card.categoryNames).font(.system(size: 13)).foregroundStyle(Color.mist).multilineTextAlignment(.center)
            Text(card.text).font(.title(38)).foregroundStyle(.white).multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
            VStack(spacing: 4) {
                Text(card.en).font(.title(23)).foregroundStyle(Color.gold)
                Text(card.vi).font(.system(size: 16)).foregroundStyle(Color.mist)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            if !card.ipa.isEmpty {
                Text(card.ipa).font(.system(size: 18)).foregroundStyle(Color.mist).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
            }
            ListenButtons(text: card.text)
            VStack(alignment: .leading, spacing: 16) {
                if let h = card.hint, !h.isEmpty { section("DÙNG KHI NÀO") { Text(h).fixedSize(horizontal: false, vertical: true) } }
                section("VÍ DỤ") {
                    Text(highlighted(card, color: .gold))
                    Text(card.exampleVi).font(.system(size: 15)).foregroundStyle(Color.mist)
                    Button { Voice.say(card.example) } label: { Label("Nghe câu ví dụ", systemImage: "speaker.wave.2.fill") }
                        .buttonStyle(QuietButton()).padding(.top, 6)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 12)
        }
        .font(.system(size: 17))
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(Color(hex: 0x0C1E3A).opacity(0.92), in: .rect(cornerRadius: 34))
        .overlay(RoundedRectangle(cornerRadius: 34).strokeBorder(Color(hex: 0x3A5E94), lineWidth: 1.5))
    }

    private func section(_ name: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.system(size: 12, weight: .bold)).tracking(1).foregroundStyle(Color(hex: 0xE0B568))
            content()
        }
    }
}
