import SwiftUI

/// Học một cụm: xem thẻ, ba vòng trắc nghiệm, tự gõ lại, rồi phát âm. Qua hết thì cụm thành "Mới thuộc".
/// Thứ tự đi từ nhận ra nghĩa tới tự nhớ ra cụm. Vòng sai được hỏi lại sau các vòng khác, không hỏi lại ngay.
struct LessonView: View {
    enum Stage { case card, choose, type, speak, result }

    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State var card: Card
    @State var stage = Stage.card
    /// Hiện điểm mẫu, đọc câu, câu đã trả lời: chỉ dùng khi chụp ảnh kiểm tra.
    var sample = false
    var sentence = false
    var shown: Bool?
    var skip = 0
    @State private var rounds: [QuizItem] = []
    @State private var asked = 0
    @State private var spoken = false
    @State private var writing = false

    /// Ba vòng trắc nghiệm, một vòng gõ và một vòng phát âm. Từ tự thêm mà thiếu phiên âm thì không có vòng phát âm.
    private var total: Int { card.mute == true ? 4 : 5 }
    private var cleared: Int {
        switch stage {
        case .card: 0
        case .choose: max(0, 3 - rounds.count)
        case .type: 3
        case .speak: spoken ? 5 : 4
        case .result: total
        }
    }

    private struct Lesson: Decodable { let questions: [QuizItem] }

    private func begin() {
        let l: Lesson? = Core.call("lesson", ["id": card.id, "salt": Int.random(in: 0..<1_000_000)])
        rounds = Array((l?.questions ?? []).dropFirst(skip))
        asked = 0
        spoken = false
        stage = rounds.isEmpty ? .type : .choose
    }

    private func answered(_ right: Bool) {
        guard !rounds.isEmpty else { return }
        let first = rounds.removeFirst()
        if !right { rounds.append(first) }
        asked += 1
        if rounds.isEmpty { stage = .type }
    }

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Thoát")
                Spacer()
                Text(stage == .card ? "Cụm mới" : stage == .result ? "Kết quả" : "Vòng \(min(cleared + 1, total)) trên \(total)").font(.system(size: 16, weight: .semibold))
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .foregroundStyle(Color.cream)
            if stage != .card, stage != .result {
                HStack(spacing: 6) {
                    ForEach(0..<total, id: \.self) { i in
                        Capsule().fill(i < cleared ? Color.gold : .white.opacity(0.14)).frame(height: 6)
                    }
                }
                .animation(.snappy, value: cleared)
                .accessibilityElement().accessibilityLabel("Đã qua \(cleared) trên \(total) vòng")
            }
            switch stage {
            case .card:
                ScrollView { CardBody(card: card) }.scrollIndicators(.hidden)
                Button("Bắt đầu \(total) vòng") { begin() }.buttonStyle(GoldButton())
            case .choose:
                if let item = rounds.first {
                    ChooseRound(item: item, shown: shown, onNext: answered).id(asked)
                } else {
                    Color.clear.onAppear(perform: begin)
                }
            case .type:
                if shown != nil {
                    TypeRound(card: card, text: "abc", result: shown, onDone: typed)
                } else {
                    TypeRound(card: card, hinted: sample, onDone: typed)
                }
            case .speak:
                SpeakStep(card: card, sentence: sentence, sample: sample, done: spoken) {
                    spoken = true
                    model.change("pass", ["id": card.id])
                } onContinue: {
                    finish()
                }
            case .result:
                result
            }
        }
        .id(card.id)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.cream)
        .night()
        .onDisappear { Voice.stop() }
        .fullScreenCover(isPresented: $writing) { SentenceView(card: card) }
    }

    private func typed() {
        guard card.mute == true else {
            stage = .speak
            return
        }
        model.change("pass", ["id": card.id])
        finish()
    }

    private func finish() {
        if let c = model.card(card.id) { card = c }
        stage = .result
    }

    private var result: some View {
        VStack(spacing: 14) {
            Spacer()
            Circle().fill(Color.gold)
                .overlay(Circle().strokeBorder(Color(hex: 0xFFE3A3), lineWidth: 4))
                .frame(width: 110, height: 110)
                .shadow(color: .gold.opacity(0.8), radius: 50)
                .padding(.bottom, 16)
            Text("Đã thuộc").font(.title(36)).foregroundStyle(.white)
            Text(card.text).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.gold)
            Text("Sau 3 ngày, app sẽ hỏi lại xem bạn còn nhớ không.").font(.system(size: 16)).foregroundStyle(Color.mist)
                .multilineTextAlignment(.center)
            Spacer()
            if let c = model.today.new.first(where: { $0.rank == 0 && $0.id != card.id }) {
                Button("Học cụm tiếp theo") {
                    card = c
                    stage = .card
                }
                .buttonStyle(GoldButton())
            }
            HStack(spacing: 10) {
                Button { writing = true } label: { Text("Tự đặt câu").frame(maxWidth: .infinity) }
                Button { dismiss() } label: { Text("Về Hôm nay").frame(maxWidth: .infinity) }
            }
            .buttonStyle(QuietButton())
            Text("Tự đặt câu là phần luyện thêm, không bắt buộc.").font(.system(size: 14)).foregroundStyle(Color.mist)
        }
    }
}

/// Một câu trắc nghiệm bốn đáp án.
struct QuestionView: View {
    let card: Card
    let form: String
    let onAnswer: (Bool) -> Void
    let onContinue: () -> Void
    @State private var question: Question?
    @State private var picked: String?

    init(card: Card, form: String, onAnswer: @escaping (Bool) -> Void, onContinue: @escaping () -> Void) {
        self.card = card
        self.form = form
        self.onAnswer = onAnswer
        self.onContinue = onContinue
        _question = State(initialValue: Core.call("question", ["id": card.id, "form": form]))
    }

    var body: some View {
        VStack(spacing: 14) {
            Text(question?.title ?? "").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.mist)
            Text(question?.prompt ?? "").font(.title(form == "fill" ? 26 : 34)).foregroundStyle(.white)
                .multilineTextAlignment(.center).padding(.bottom, 8)
            ForEach(question?.options ?? []) { o in
                Button {
                    guard picked == nil else { return }
                    picked = o.id
                    onAnswer(o.id == card.id)
                } label: {
                    HStack {
                        Text(o.text).font(.system(size: 17, weight: .semibold)).multilineTextAlignment(.leading)
                        Spacer()
                        if picked != nil, o.id == card.id { Image(systemName: "checkmark").foregroundStyle(Color.good) }
                        if picked == o.id, o.id != card.id { Image(systemName: "xmark").foregroundStyle(Color.bad) }
                    }
                    .padding(.horizontal, 18).frame(maxWidth: .infinity, minHeight: 60)
                    .background(fill(o.id), in: .rect(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(border(o.id), lineWidth: 1.5))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if let picked {
                Text(picked == card.id ? "Đúng rồi" : "“\(card.text)” nghĩa là: \(card.en) (\(card.vi)).")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(picked == card.id ? Color.good : .bad)
            }
            Spacer()
            if picked != nil { Button("Tiếp tục", action: onContinue).buttonStyle(GoldButton()) }
        }
    }

    private func fill(_ id: String) -> Color {
        guard let picked else { return Color(hex: 0x17294A) }
        return id == card.id ? Color(hex: 0x1D3D30) : id == picked ? Color(hex: 0x47242B) : Color(hex: 0x17294A)
    }

    private func border(_ id: String) -> Color {
        guard let picked else { return Color(hex: 0x46638D) }
        return id == card.id ? .good : id == picked ? .bad : Color(hex: 0x46638D)
    }
}

/// Đọc cụm từ hoặc câu ví dụ. iPhone tự chấm từng âm, cần từ 80 điểm.
struct SpeakView: View {
    let card: Card
    var sentence = false
    var sample = false
    var done = false
    let onPass: () -> Void
    var onContinue: (() -> Void)?
    @State private var started = false
    @StateObject private var tape = Tape()
    @State private var grading = false
    @State private var score: Pronunciation?
    @State private var problem = ""

    private var text: String { sentence ? card.example : card.text }
    private var passed: Bool { score?.ok ?? false }
    private var listening: Bool { tape.recording }

    private var scored: Pronunciation? { score.flatMap { $0.problem.isEmpty ? $0 : nil } }
    private var trouble: String? { [problem, score?.problem ?? "", tape.problem ?? ""].first { !$0.isEmpty } }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 16) {
                    if let scored {
                        ScoreRing(score: scored.score, passed: scored.ok)
                    } else {
                        status.frame(minHeight: 120)
                    }
                    VStack(spacing: 8) {
                        PhraseMarks(text: text, words: scored?.words ?? [])
                        if sentence {
                            Text(card.exampleVi).font(.system(size: 15)).foregroundStyle(Color.mist)
                        } else {
                            Text(card.ipa).font(.system(size: 18)).foregroundStyle(Color.mist)
                            Text(card.en).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.gold)
                            Text(card.vi).font(.system(size: 15)).foregroundStyle(Color.mist)
                        }
                    }
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
                    ListenButtons(text: text).disabled(listening || grading)
                    if let scored { Fixes(words: scored.words) }
                }
                .frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            .scrollIndicators(.hidden)
            controls
        }
        .onAppear {
            if sample { score = Self.example(card, text) }
            Task { await Grader.shared.warm() }
        }
        .task {
            // Vào phần phát âm thì tự đọc mẫu một lần, trừ khi người học đã bấm đọc.
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled, !started, !sample { Voice.say(text) }
        }
        .onDisappear {
            tape.cancel()
        }
    }

    /// Phần trên khi chưa có điểm. Không có bộ chấm thì không hiện điểm hay màu.
    @ViewBuilder private var status: some View {
        VStack(spacing: 8) {
            if listening {
                Text("Đang nghe…").font(.system(size: 20, weight: .semibold)).foregroundStyle(Color.gold)
            } else if grading {
                ProgressView("Đang chấm…").controlSize(.large)
            } else if let trouble {
                Text(trouble).font(.system(size: 16)).foregroundStyle(Color.bad)
            } else {
                Text(sentence ? "Hãy đọc cả câu" : "Hãy đọc cụm này").font(.system(size: 20, weight: .semibold)).foregroundStyle(Color.cream)
                Text(sentence ? "Luyện thêm, không bắt buộc. Đạt từ 80 điểm" : "Cần từ 80 điểm để qua")
                    .font(.system(size: 14)).foregroundStyle(Color.mist)
            }
        }
        .multilineTextAlignment(.center)
    }

    private var controls: some View {
        ZStack {
            Button { listening ? stop() : listen() } label: {
                Image(systemName: listening ? "stop.fill" : "mic.fill").font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(Color.ink).frame(width: 76, height: 76).background(Color.gold, in: .circle)
                    .shadow(color: .gold.opacity(listening ? 0.8 : 0.3), radius: listening ? 28 : 12)
            }
            .disabled(grading)
            .accessibilityLabel(listening ? "Dừng" : passed ? "Đọc lại" : "Bấm để đọc")
            if done || passed, !listening, let onContinue {
                HStack {
                    Spacer()
                    Button(action: onContinue) { Label("Tiếp", systemImage: "arrow.right").labelStyle(.titleAndIcon) }
                        .buttonStyle(QuietButton())
                }
            }
        }
        .padding(.top, 12)
    }

    private func stop() {
        tape.finish()
    }

    private func listen() {
        started = true
        Voice.stop()
        score = nil
        problem = ""
        tape.start(long: sentence) { audio in
            grading = true
            Task {
                if let p = await Grader.shared.grade(audio, id: card.id, sentence: sentence ? card.exampleNo ?? 1 : 0) {
                    score = p
                    if p.ok { onPass() }
                } else {
                    problem = "Không chấm được bản ghi này. Bạn thử lại nhé."
                }
                grading = false
            }
        }
    }

    /// Điểm mẫu để chụp ảnh. Cụm khác thì mọi từ đều có âm sai, là trường hợp cần nhiều chỗ nhất.
    private static func example(_ card: Card, _ text: String) -> Pronunciation {
        guard card.id != "v41" || text != card.text else { return example }
        let words = text.split(separator: " ").map { w in
            Pronunciation.Word(text: String(w), score: 50, missed: false, parts: [.init(text: String(w), score: 50)],
                               sounds: [.init(ipa: "ʒ", score: 22), .init(ipa: "eɪ", score: 64)])
        }
        return Pronunciation(ok: false, score: 41, words: words, problem: "")
    }

    private static let example = Pronunciation(
        ok: false, score: 72,
        words: [
            .init(text: "draw", score: 91, missed: false, parts: [.init(text: "d", score: 95), .init(text: "r", score: 72), .init(text: "aw", score: 90)],
                  sounds: [.init(ipa: "d", score: 95), .init(ipa: "r", score: 72), .init(ipa: "ɔ", score: 90)]),
            .init(text: "a", score: 96, missed: false, parts: [.init(text: "a", score: 96)], sounds: [.init(ipa: "ə", score: 96)]),
            .init(text: "conclusion", score: 58, missed: false,
                  parts: [.init(text: "con", score: 84), .init(text: "c", score: 88), .init(text: "l", score: 64), .init(text: "u", score: 85), .init(text: "si", score: 22), .init(text: "on", score: 86)],
                  sounds: [.init(ipa: "k", score: 90), .init(ipa: "l", score: 64), .init(ipa: "ʒ", score: 22)]),
        ],
        problem: "")
}

/// Xanh là đạt, vàng là gần đạt, đỏ là sai.
private func shade(_ score: Int) -> Color { score >= 80 ? .good : score >= 60 ? .gold : .bad }

/// Vòng điểm sáng dần như trăng lên trên nền trời đêm.
struct ScoreRing: View {
    let score: Int
    let passed: Bool
    @State private var shown = 0.0

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                arc(1).stroke(Color.chip, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                arc(shown).stroke(shade(score), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .shadow(color: shade(score).opacity(0.6), radius: 12)
                Text("\(score)").font(.system(size: 50, design: .serif)).foregroundStyle(shade(score))
            }
            .frame(width: 128, height: 128)
            Text(passed ? "Phát âm đạt" : "Chưa đạt, cần từ 80").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.cream)
                .padding(.top, -14)
        }
        .onAppear { withAnimation(.easeOut(duration: 0.7)) { shown = Double(score) / 100 } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(score) trên 100 điểm. \(passed ? "Đạt" : "Chưa đạt")")
    }

    /// Cung 270 độ, hở ở phía dưới.
    private func arc(_ part: Double) -> some Shape {
        Circle().trim(from: 0, to: 0.75 * max(part, 0.001)).rotation(.degrees(135))
    }
}

/// Cụm từ tô màu từng chữ theo điểm của âm. Chữ sai còn được gạch chân để không chỉ dựa vào màu.
struct PhraseMarks: View {
    let text: String
    let words: [Pronunciation.Word]

    var body: some View {
        Text(marked).font(.title(text.count > 40 ? 24 : text.count > 16 ? 30 : 38)).multilineTextAlignment(.center)
            .accessibilityLabel(spoken)
    }

    private var marked: AttributedString {
        guard !words.isEmpty else {
            var plain = AttributedString(text)
            plain.foregroundColor = .white
            return plain
        }
        var out = AttributedString()
        for (i, w) in words.enumerated() {
            if i > 0 { out += AttributedString(" ") }
            for p in w.parts {
                var s = AttributedString(p.text)
                s.foregroundColor = shade(p.score)
                if p.score < 60 { s.underlineStyle = .single }
                out += s
            }
        }
        return out
    }

    private var spoken: String {
        let bad = words.filter { w in w.missed || w.parts.contains { $0.score < 80 } }.map(\.text)
        return bad.isEmpty ? text : "\(text). Cần sửa: \(bad.joined(separator: ", "))"
    }
}

/// Những âm cần sửa, nặng nhất trước.
struct Fixes: View {
    let words: [Pronunciation.Word]

    private struct Fix: Identifiable {
        let id: Int
        let word, sound: String
        let score: Int
    }

    private var fixes: [Fix] {
        let missed = words.filter(\.missed).map { ($0.text, "Không nghe thấy", 0) }
        let sounds = words.filter { !$0.missed }.flatMap { w in w.sounds.filter { $0.score < 80 }.map { (w.text, "/\($0.ipa)/", $0.score) } }
        return (missed + sounds).sorted { $0.2 < $1.2 }.prefix(6).enumerated().map { Fix(id: $0, word: $1.0, sound: $1.1, score: $1.2) }
    }

    var body: some View {
        if !fixes.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Âm cần luyện lại").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mist)
                // Xếp hết chiều ngang, không đủ chỗ thì xuống dòng.
                Flow(gap: 8) {
                    ForEach(fixes) { f in
                        HStack(spacing: 8) {
                            Text(f.sound).font(.system(size: 17, weight: .semibold)).foregroundStyle(shade(f.score))
                            Text(f.word).font(.system(size: 15)).foregroundStyle(Color.cream)
                            Text("\(f.score)").font(.system(size: 15, weight: .bold)).foregroundStyle(shade(f.score))
                        }
                        .padding(.horizontal, 12).frame(minHeight: 36)
                        .background(Color.chip, in: .capsule)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).panel()
        }
    }
}

/// Kiểm tra mốc trong app: ba câu khác dạng, đúng liền ba lần thì lên mốc.
struct MilestoneView: View {
    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State var card: Card
    @State private var round = 0
    @State private var count: Int
    @State private var advanced = false
    @State private var finished = false

    init(card: Card) {
        _card = State(initialValue: card)
        _count = State(initialValue: card.streak)
    }

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44) }
                    .accessibilityLabel("Thoát")
                Spacer()
                HStack(spacing: 8) {
                    ForEach(0..<3) { i in
                        Circle().fill(i < count ? Color.gold : Color(hex: 0x13294A))
                            .overlay(Circle().strokeBorder(Color(hex: 0x7F90AC), lineWidth: 1.5)).frame(width: 18, height: 18)
                    }
                }
                .accessibilityElement().accessibilityLabel("Đúng \(count) trên 3 lần")
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .foregroundStyle(Color.cream)
            if finished {
                Spacer()
                Text(rankNames[min(card.rank, rankNames.count - 1)]).font(.title(34)).foregroundStyle(.white)
                Text(card.text).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.gold)
                Text(advanced ? "Đúng 3 lần liên tiếp nên cụm lên mốc mới." : "Hôm nay cụm này đã đủ 3 lần đúng.")
                    .foregroundStyle(Color.mist)
                Spacer()
                if let c = model.today.due.first(where: { $0.id != card.id }) {
                    Button("Cụm tiếp theo") {
                        card = c
                        count = c.streak
                        finished = false
                        round += 1
                    }
                    .buttonStyle(GoldButton())
                }
                Button("Về Hôm nay") { dismiss() }.buttonStyle(QuietButton())
            } else {
                QuestionView(card: card, form: ["meaning", "phrase", "fill"][min(count, 2)]) { ok in
                    let a: Answer? = Core.call("answer", ["id": card.id, "choice": ok ? card.id : "", "widget": false])
                    advanced = a?.advanced ?? false
                    pending = a?.count ?? 0
                } onContinue: {
                    count = pending
                    round += 1
                    guard count >= 3 else { return }
                    model.change("today")
                    if let c = model.card(card.id) { card = c }
                    finished = true
                }
                .id(round)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.cream)
        .night()
    }

    @State private var pending = 0
}
