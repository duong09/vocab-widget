import SwiftUI

/// Tự viết một câu với cụm đang học và nhờ AI chấm. Luyện thêm, không tính vào phần học.
struct SentenceView: View {
    let card: Card
    @Environment(\.dismiss) private var dismiss
    @State var text = ""
    @State var verdict: Verdict?
    @State private var busy = false
    @State private var problem = ""
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                TopBar(title: "Tự đặt câu") { dismiss() }
                ScrollView {
                    VStack(spacing: 16) {
                        VStack(spacing: 6) {
                            Text(card.text).font(.title(32)).foregroundStyle(Color.snow)
                            Text(card.en).font(.system(size: 17)).foregroundStyle(Color.gold)
                            Text(card.vi).font(.system(size: 15)).foregroundStyle(Color.mist)
                        }
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                        Field(name: "Câu của bạn", text: $text, hint: "Viết về việc hằng ngày của bạn cho dễ nhớ", lines: 3...6)
                            .focused($typing)
                            .onChange(of: text) { verdict = nil }
                        if let verdict { result(verdict) }
                        if !problem.isEmpty { Text(problem).font(.system(size: 15)).foregroundStyle(Color.bad) }
                        if !AI.ready { KeyHint(text: "Chấm câu cần khóa AI miễn phí của Google và cần mạng.") }
                        Text("Luyện thêm, không bắt buộc. Câu được gửi tới Google để chấm, nên đừng viết tên thật hay chuyện riêng.")
                            .font(.system(size: 14)).foregroundStyle(Color.mist).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .scrollIndicators(.hidden).shadowRoom().scrollDismissesKeyboard(.interactively)
                Button(action: check) {
                    if busy { ProgressView().tint(Color.ink) } else { Text(verdict == nil ? "Chấm câu này" : "Viết câu khác") }
                }
                .buttonStyle(GoldButton())
                .disabled(busy || !AI.ready || text.split(separator: " ").count < 3)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(Color.cream)
            .night()
            .toolbar(.hidden, for: .navigationBar)
        }
        .onDisappear { Voice.stop() }
    }

    private func check() {
        if verdict != nil {
            text = ""
            verdict = nil
            typing = true
            return
        }
        typing = false
        problem = ""
        busy = true
        let sentence = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
        Task {
            defer { busy = false }
            do {
                let v = try await Judge.check(sentence, card: card)
                withAnimation(.snappy) { verdict = v }
            } catch { problem = error.localizedDescription }
        }
    }

    private func result(_ v: Verdict) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Moon(happy: v.good)
                Text(v.good ? "Câu đúng rồi!" : "Gần được rồi, xem chỗ sửa nhé").font(.system(size: 18, weight: .bold)).foregroundStyle(v.good ? Color.good : .gold)
            }
            VStack(alignment: .leading, spacing: 8) {
                row("Dùng đúng cụm", v.usesPhrase)
                row("Ngữ pháp", v.grammar)
                row("Hợp ngữ cảnh", v.context)
            }
            Text(v.comment).font(.system(size: 16)).fixedSize(horizontal: false, vertical: true)
            if !v.good { sentence("CÂU ĐÃ SỬA", v.corrected) }
            if !v.suggestion.isEmpty { sentence("CÂU GỢI Ý", v.suggestion) }
            Text("AI chấm nên có thể sai.").font(.system(size: 13)).foregroundStyle(Color.mist)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).panel()
    }

    private func row(_ name: String, _ ok: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(ok ? Color.good : .bad)
            Text(name).font(.system(size: 16, weight: .semibold))
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(name): \(ok ? "đạt" : "chưa đạt")")
    }

    private func sentence(_ name: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.system(size: 12, weight: .bold)).tracking(1).foregroundStyle(Color.label)
            HStack(alignment: .top, spacing: 8) {
                Text(s).font(.system(size: 17)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button { Voice.say(s) } label: { Image(systemName: "speaker.wave.2.fill").frame(width: 44, height: 44).contentShape(.rect) }
                    .foregroundStyle(Color.gold).accessibilityLabel("Nghe câu này").padding(.vertical, -10)
            }
        }
    }
}
