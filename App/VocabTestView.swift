import SwiftUI

/// Một câu của bài đo: chọn nghĩa đúng trong bốn nghĩa.
struct TestWord: Decodable {
    let text, answer: String
    let options: [String]
}

struct TestWords: Decodable { let words: [TestWord] }

private struct Scored: Decodable {
    let ok: Bool
    let missed: [Choice]
}

/// Đo vốn từ bằng câu hỏi trắc nghiệm. Có nút Không biết để khỏi phải đoán, còn đoán trúng thì lõi trừ đi.
struct VocabTestView: View {
    enum Stage { case intro, asking, unsure, result }

    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State var stage = Stage.intro
    @State var at = 0
    @State private var words: [TestWord] = []
    /// Nghĩa đã chọn cho từng từ, trống là không biết.
    @State private var answers: [String: String] = [:]
    /// Từ chọn sai và nghĩa đúng của nó.
    @State var missed: [Choice] = []
    /// Đang cho thấy đáp án vừa chọn trước khi sang câu sau, bấm thêm thì không tính.
    @State private var moving = false

    var body: some View {
        VStack(spacing: 20) {
            TopBar(title: "Đo vốn từ") { dismiss() }
            switch stage {
            case .intro: intro
            case .asking: asking
            case .unsure: unsure
            case .result: result
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.cream)
        .night()
        .onAppear { if words.isEmpty { load() } }
    }

    private func load() {
        let t: TestWords? = Core.call("vocab_words", ["salt": Int(Date().timeIntervalSince1970)])
        words = t?.words ?? []
    }

    private func start() {
        load()
        answers = [:]
        at = 0
        stage = .asking
    }

    private func answer(_ sense: String) {
        guard !moving, at < words.count else { return }
        answers[words[at].text] = sense
        moving = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            moving = false
            if at + 1 < words.count { at += 1 } else { finish() }
        }
    }

    private func finish() {
        let r: Scored? = Core.call("vocab_score", ["answers": answers])
        missed = r?.missed ?? []
        model.reload()
        stage = r?.ok == true ? .result : .unsure
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer(minLength: 0)
            Text("Bạn biết khoảng\nbao nhiêu từ?").font(.title(34)).foregroundStyle(Color.snow)
            VStack(alignment: .leading, spacing: 14) {
                line("rectangle.stack", "Bạn trả lời \(words.count) câu, mất khoảng 5 phút.")
                line("checkmark", "Mỗi câu có một từ tiếng Anh và bốn nghĩa, bạn chọn nghĩa đúng.")
                line("questionmark", "Không biết thì chọn Không biết, đừng đoán. Đoán bừa làm kết quả bị trừ.")
                line("arrow.up.forward", "Sau đó app dạy bù các từ thông dụng bạn còn thiếu trước từ hiếm.")
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading).panel()
            Spacer(minLength: 0)
            Button("Bắt đầu") { start() }.buttonStyle(GoldButton())
        }
    }

    private func line(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.gold).frame(width: 24)
            Text(text).font(.system(size: 16)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var asking: some View {
        VStack(spacing: 20) {
            ProgressView(value: Double(at), total: Double(max(words.count, 1))).tint(.gold)
                .accessibilityLabel("Câu \(at + 1) trên \(words.count)")
            Spacer(minLength: 0)
            if at < words.count {
                let word = words[at]
                VStack(spacing: 8) {
                    Text(word.text).font(.title(44)).foregroundStyle(Color.snow).lineLimit(1).minimumScaleFactor(0.5)
                    Text("Từ này nghĩa là gì?").font(.system(size: 16)).foregroundStyle(Color.mist)
                }
                .id(at).transition(.opacity)
                Spacer(minLength: 0)
                VStack(spacing: 12) {
                    ForEach(word.options, id: \.self) { sense($0, of: word) }
                    sense("", of: word)
                }
                .allowsHitTesting(!moving)
            }
            Button("Quay lại câu trước") { at -= 1 }
                .font(.system(size: 15, weight: .medium)).foregroundStyle(Color.mist).frame(minHeight: 44)
                .buttonStyle(.plain).opacity(at > 0 ? 1 : 0).disabled(at == 0 || moving)
        }
        .animation(.easeOut(duration: 0.15), value: at)
    }

    /// Một nghĩa để chọn, trống là nút Không biết. Chỉ tô câu đã chọn, không báo đúng sai giữa bài.
    private func sense(_ text: String, of word: TestWord) -> some View {
        let on = answers[word.text] == text
        return Button { answer(text) } label: {
            Text(text.isEmpty ? "Không biết" : text)
                .font(.system(size: 17, weight: text.isEmpty ? .medium : .semibold))
                .foregroundStyle(on ? Color.ink : text.isEmpty ? .mist : .cream)
                .padding(.horizontal, 18).frame(maxWidth: .infinity, minHeight: 56, alignment: text.isEmpty ? .center : .leading)
                .background(on ? Color.glow : .chip, in: .rect(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(on ? Color.rim : .edge, lineWidth: 1.5))
                .contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    private var unsure: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()
            Text("Lần này chưa đo được").font(.title(32)).foregroundStyle(Color.snow)
            Text("Bạn chọn sai \(missed.count) trên \(words.count) câu, nhiều câu có vẻ là đoán nên con số sẽ không đúng. Lần sau gặp từ lạ, bạn chọn Không biết. Kết quả cũ, nếu có, vẫn được giữ.")
                .font(.system(size: 17)).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Làm lại") { start() }.buttonStyle(GoldButton())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var result: some View {
        if let v = model.today.vocab {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Bạn biết khoảng").font(.system(size: 16)).foregroundStyle(Color.mist)
                        Text(v.text).font(.title(34)).foregroundStyle(Color.snow).fixedSize(horizontal: false, vertical: true)
                        Text("Đây là ước lượng trong \(VocabScore.number(v.top)) từ thông dụng nhất, tính theo dạng gốc của từ. Mỗi lần đo có thể lệch vài trăm từ.")
                            .font(.system(size: 14)).foregroundStyle(Color.mist).fixedSize(horizontal: false, vertical: true)
                        if let e = v.earlier {
                            Text("Lần đo trước: \(e).").font(.system(size: 14)).foregroundStyle(Color.mist)
                        }
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Bạn biết bao nhiêu ở từng nhóm").font(.system(size: 16, weight: .semibold))
                        ForEach(Array(v.bands.enumerated()), id: \.0) { i, b in
                            band(i == 0 ? 1 : v.bands[i - 1].to + 1, b)
                        }
                        Text("Nhóm trên cùng là các từ gặp nhiều nhất. Nhóm dưới 90% được tính là còn thiếu.")
                            .font(.system(size: 14)).foregroundStyle(Color.mist).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(20).panel()
                    Text(plan(v)).font(.system(size: 16)).fixedSize(horizontal: false, vertical: true)
                    if !missed.isEmpty { MissedWords(list: missed) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden).shadowRoom()
            Button("Xong") { dismiss() }.buttonStyle(GoldButton())
            Button("Đo lại") { start() }.font(.system(size: 15, weight: .medium)).foregroundStyle(Color.mist)
                .frame(minHeight: 44).buttonStyle(.plain)
        } else {
            intro
        }
    }

    private func plan(_ v: VocabScore) -> String {
        if v.gaps == 0 { return "Kho hiện chưa có cụm nào dạy từ thông dụng bạn còn thiếu, nên app dạy theo chủ đề bạn chọn." }
        let left = v.gaps - v.learned
        if left == 0 { return "Bạn đã học hết \(v.gaps) cụm bù từ thông dụng trong kho. App dạy tiếp theo chủ đề bạn chọn." }
        return "Khoảng một nửa số cụm mới mỗi ngày sẽ dạy từ thông dụng và từ học thuật bạn còn thiếu, nửa còn lại theo chủ đề bạn chọn. Kho đang có \(left) cụm bù chưa học."
    }

    private func band(_ from: Int, _ b: VocabScore.Band) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Từ \(VocabScore.number(from)) đến \(VocabScore.number(b.to))").font(.system(size: 14))
                Spacer()
                Text("\(b.known)%").font(.system(size: 14, weight: .semibold)).monospacedDigit()
            }
            GeometryReader { g in
                Capsule().fill(Color.track)
                Capsule().fill(Color.gold).frame(width: g.size.width * CGFloat(b.known) / 100)
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Các từ chọn sai trong bài đo, kèm nghĩa đúng để xem lại.
struct MissedWords: View {
    let list: [Choice]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Từ bạn chọn sai").font(.system(size: 16, weight: .semibold))
            ForEach(list) { w in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(w.id).font(.title(18)).foregroundStyle(Color.snow)
                    Spacer(minLength: 0)
                    Text(w.text).font(.system(size: 15)).foregroundStyle(Color.mist).multilineTextAlignment(.trailing)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading).panel()
    }
}
