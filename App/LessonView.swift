import SwiftUI

/// Học một cụm: xem thẻ rồi đọc. Phát âm đạt thì cụm thành "Mới thuộc".
struct LessonView: View {
    enum Stage { case card, speak, result }

    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State var card: Card
    @State var stage = Stage.card
    /// Hiện điểm mẫu, chỉ dùng khi chụp ảnh kiểm tra.
    var sample = false

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Thoát")
                Spacer()
                Text(stage == .card ? "Cụm mới" : stage == .speak ? "Phát âm" : "Kết quả").font(.system(size: 16, weight: .semibold))
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .foregroundStyle(Color.cream)
            switch stage {
            case .card:
                ScrollView { CardBody(card: card) }.scrollIndicators(.hidden)
                Button("Luyện phát âm") { stage = .speak }.buttonStyle(GoldButton())
            case .speak:
                SpeakView(card: card, sample: sample) {
                    model.change("pass", ["id": card.id])
                } onContinue: {
                    if let c = model.card(card.id) { card = c }
                    stage = .result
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
            Button("Về Hôm nay") { dismiss() }.buttonStyle(QuietButton())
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
                Text(picked == card.id ? "Đúng rồi" : "“\(card.text)” nghĩa là \(card.vi).")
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

/// Đọc cụm từ. Có khóa Azure thì chấm từng âm và cần 80 điểm, chưa có thì iPhone kiểm có nghe ra đúng cụm.
struct SpeakView: View {
    let card: Card
    var sample = false
    let onPass: () -> Void
    let onContinue: () -> Void
    @StateObject private var ear = Ear()
    @StateObject private var tape = Tape()
    @State private var grading = false
    @State private var score: Pronunciation?
    @State private var heardRight: Bool?
    @State private var problem = ""

    private struct Match: Decodable { let ok: Bool }

    private var passed: Bool { score?.ok ?? heardRight ?? false }
    private var listening: Bool { ear.listening || tape.recording }

    var body: some View {
        VStack(spacing: 14) {
            Text(card.text).font(.title(36)).foregroundStyle(.white).multilineTextAlignment(.center)
            Text(card.ipa).font(.system(size: 17)).foregroundStyle(Color(hex: 0xE0B568))
            HStack(spacing: 12) {
                Button("Nghe mẫu") { Voice.say(card.text) }
                Button("Nghe chậm") { Voice.say(card.text, slow: true) }
            }
            .buttonStyle(QuietButton()).disabled(listening || grading)
            ScrollView {
                VStack(spacing: 16) { outcome }.frame(maxWidth: .infinity).padding(.top, 10)
            }
            .scrollIndicators(.hidden)
            if passed {
                Button("Tiếp tục", action: onContinue).buttonStyle(GoldButton())
                Button("Đọc lại") { listen() }.font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.gold).frame(minHeight: 44)
            } else {
                Button { listening ? stop() : listen() } label: {
                    Image(systemName: listening ? "stop.fill" : "mic.fill").font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(Color.ink).frame(width: 84, height: 84).background(Color.gold, in: .circle)
                }
                .disabled(grading)
                .accessibilityLabel(listening ? "Dừng" : "Bấm để đọc")
                Text(Azure.ready || sample ? "Cần từ 80 điểm để qua" : "Chưa chấm điểm. Thêm khóa Azure trong Cài đặt để chấm từng âm.")
                    .font(.system(size: 14)).foregroundStyle(Color.mist).multilineTextAlignment(.center)
            }
        }
        .onAppear { if sample { score = Self.example } }
        .onDisappear {
            ear.cancel()
            tape.cancel()
        }
    }

    @ViewBuilder private var outcome: some View {
        if listening {
            Text(ear.heard.isEmpty ? "Đang nghe…" : ear.heard).font(.system(size: 17)).foregroundStyle(Color.mist)
        } else if grading {
            ProgressView("Đang chấm…")
        } else if let score, score.problem.isEmpty {
            ScoreView(score: score)
        } else if let heardRight {
            Text(heardRight ? "iPhone nghe đúng rồi" : "iPhone chưa nghe ra đúng")
                .font(.system(size: 18, weight: .bold)).foregroundStyle(heardRight ? Color.good : .bad)
            if !heardRight {
                Text(ear.heard.isEmpty ? "iPhone không nghe thấy gì." : "iPhone nghe thành: “\(ear.heard)”").foregroundStyle(Color.mist)
            }
        }
        let trouble = [problem, score?.problem ?? "", ear.problem ?? "", tape.problem ?? ""].first { !$0.isEmpty }
        if let trouble, !listening, !grading {
            Text(trouble).font(.system(size: 16)).foregroundStyle(Color.bad).multilineTextAlignment(.center)
        }
    }

    private func stop() {
        ear.finish()
        tape.finish()
    }

    private func listen() {
        Voice.stop()
        score = nil
        heardRight = nil
        problem = ""
        guard Azure.ready else {
            ear.start { heard in
                let m: Match? = Core.call("speech", ["expected": card.text, "heard": heard, "sentence": false])
                heardRight = m?.ok ?? false
                if heardRight == true { onPass() }
            }
            return
        }
        tape.start { wav in
            grading = true
            Task {
                switch await Azure.grade(wav, text: card.text) {
                case .success(let p):
                    score = p
                    if p.ok { onPass() }
                case .failure(let e):
                    problem = e.text
                }
                grading = false
            }
        }
    }

    private static let example = Pronunciation(
        ok: false, score: 72,
        words: [
            .init(text: "draw", score: 91, missed: false, sounds: [.init(ipa: "d", score: 95), .init(ipa: "r", score: 88), .init(ipa: "ɔ", score: 90)]),
            .init(text: "a", score: 96, missed: false, sounds: [.init(ipa: "ə", score: 96)]),
            .init(text: "conclusion", score: 58, missed: false, sounds: [
                .init(ipa: "k", score: 90), .init(ipa: "ə", score: 84), .init(ipa: "n", score: 81), .init(ipa: "k", score: 66), .init(ipa: "l", score: 41),
                .init(ipa: "u", score: 70), .init(ipa: "ʒ", score: 22), .init(ipa: "ə", score: 80), .init(ipa: "n", score: 35),
            ]),
        ],
        problem: "")
}

/// Điểm chung, rồi điểm từng từ và từng âm. Xanh là đạt, vàng là gần đạt, đỏ là sai.
struct ScoreView: View {
    let score: Pronunciation

    private func color(_ s: Int) -> Color { s >= 80 ? .good : s >= 60 ? .gold : .bad }

    private var worst: (String, Pronunciation.Sound)? {
        score.words.flatMap { w in w.sounds.map { (w.text, $0) } }.filter { $0.1.score < 80 }.min { $0.1.score < $1.1.score }
    }

    var body: some View {
        VStack(spacing: 14) {
            Text("\(score.score)").font(.system(size: 60, weight: .bold)).foregroundStyle(color(score.score))
                .accessibilityLabel("\(score.score) trên 100 điểm")
            Text(score.ok ? "Phát âm đạt" : "Chưa đạt, cần từ 80").font(.system(size: 17, weight: .bold)).foregroundStyle(score.ok ? Color.good : .bad)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(score.words.enumerated()), id: \.0) { _, w in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(w.text).font(.system(size: 18, weight: .bold))
                            Spacer()
                            Text(w.missed ? "Không nghe thấy" : "\(w.score)").font(.system(size: 16, weight: .bold))
                        }
                        .foregroundStyle(color(w.score))
                        Flow(gap: 6) {
                            ForEach(Array(w.sounds.enumerated()), id: \.0) { _, s in
                                VStack(spacing: 0) {
                                    Text(s.ipa).font(.system(size: 18, weight: .semibold))
                                    Text("\(s.score)").font(.system(size: 11, weight: .medium))
                                }
                                .foregroundStyle(color(s.score))
                                .frame(minWidth: 34).padding(.vertical, 4)
                                .background(Color.chip, in: .rect(cornerRadius: 10))
                            }
                        }
                    }
                }
            }
            .padding(16).panel()
            if let (word, sound) = worst {
                Text("Luyện lại âm /\(sound.ipa)/ trong từ “\(word)”.").font(.system(size: 16)).foregroundStyle(Color.cream).multilineTextAlignment(.center)
            }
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
                Text(rankNames[min(card.rank, 5)]).font(.title(34)).foregroundStyle(.white)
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
