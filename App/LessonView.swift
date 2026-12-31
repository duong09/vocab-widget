import SwiftUI

/// Học một nhóm tới ba cụm: xem cả nhóm, rồi các vòng của ba cụm đan xen nhau, từ chọn, điền, tự nhớ tới phát âm.
/// Vòng sai được hỏi lại sau các vòng khác, không hỏi lại ngay. Cụm qua hết các vòng của mình thì thành "Mới thuộc".
struct LessonView: View {
    enum Stage { case cards, rounds, result }

    /// Màn mở sẵn khi chụp ảnh kiểm tra.
    struct Pose {
        var step = ""
        var shown: TypeRound.Outcome?
        var text = ""
        var sample = false
        var sentence = false
        var result = false
    }

    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State var cards: [Card]
    var pose: Pose?
    @State private var stage = Stage.cards
    @State private var at = 0
    @State private var rounds: [Round] = []
    @State private var total = 0
    @State private var asked = 0
    @State private var missed: [String: Int] = [:]
    @State private var passed: Set<String> = []
    @State private var flashing = false

    /// Hỏi lại từ chừng này lần thì cụm vào bộ Hay quên của flashcard.
    private static let weak = 2
    fileprivate static let again = "Tiếp, cụm này sẽ hỏi lại"

    private struct Drill: Decodable { let rounds: [Round] }

    private var round: Round? { rounds.first }
    private var rest: [Card] { model.today.new.filter { c in c.rank == 0 && !cards.contains { $0.id == c.id } } }
    private var title: String {
        switch stage {
        case .cards: cards.count > 1 ? "Cụm mới \(at + 1) trên \(cards.count)" : "Cụm mới"
        case .rounds: round?.title ?? ""
        case .result: "Kết quả"
        }
    }

    var body: some View {
        VStack(spacing: 20) {
            StudyHeader(title: title) { dismiss() }
            switch stage {
            case .cards: viewing
            case .rounds:
                StepBar(done: total - rounds.count, total: total, name: "vòng")
                if let round, let card = cards.first(where: { $0.id == round.id }) { asking(round, card).id(asked) }
            case .result: result
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.cream)
        .night()
        .onAppear(perform: strike)
        .onDisappear { Voice.stop() }
        .fullScreenCover(isPresented: $flashing, onDismiss: { dismiss() }) { FlashcardView() }
    }

    @ViewBuilder private var viewing: some View {
        if at < cards.count {
            ScrollView { CardBody(card: cards[at]) }.scrollIndicators(.hidden).shadowRoom().id(at)
            Button(at + 1 < cards.count ? "Xem cụm tiếp theo" : "Bắt đầu") {
                Voice.stop()
                if at + 1 < cards.count { at += 1 } else { begin() }
            }
            .buttonStyle(GoldButton())
        }
    }

    @ViewBuilder private func asking(_ round: Round, _ card: Card) -> some View {
        switch round.step {
        case "choose":
            if let item = round.item {
                ChooseRound(round: round, item: item, again: Self.again, shown: pose?.shown.map { $0 == .right }, onNext: answered)
            }
        case "speak":
            SpeakStep(card: card, sentence: pose?.sentence ?? false, sample: pose?.sample ?? false, done: passed.contains(card.id)) {
                pass(card.id)
            } onContinue: {
                answered(true)
            }
        default:
            TypeRound(card: card, round: round, again: Self.again, text: pose?.text ?? "", outcome: pose?.shown, still: pose != nil, onNext: answered)
        }
    }

    private func begin() {
        let d: Drill? = Core.call("drill", ["ids": cards.map(\.id), "salt": Int.random(in: 0..<1_000_000)])
        rounds = d?.rounds ?? []
        total = rounds.count
        asked = 0
        missed = [:]
        passed = []
        stage = rounds.isEmpty ? .cards : .rounds
    }

    private func answered(_ right: Bool) {
        guard !rounds.isEmpty else { return }
        let round = rounds.removeFirst()
        if right {
            // Cụm không có phiên âm thì không có vòng phát âm, qua vòng gõ cuối là xong.
            if !rounds.contains(where: { $0.id == round.id }) { pass(round.id) }
        } else {
            missed[round.id, default: 0] += 1
            if missed[round.id] == Self.weak { model.change("remember", ["id": round.id, "known": false]) }
            // Hỏi lại sau hai vòng khác, nhưng vẫn trước phần phát âm.
            let last = rounds.firstIndex { $0.step == "speak" } ?? rounds.count
            rounds.insert(round, at: min(2, last))
        }
        asked += 1
        if rounds.isEmpty { stage = .result }
    }

    private func pass(_ id: String) {
        guard passed.insert(id).inserted else { return }
        model.change("pass", ["id": id])
    }

    private func strike() {
        guard let pose, stage == .cards else { return }
        if pose.result {
            missed = cards.last.map { [$0.id: Self.weak] } ?? [:]
            stage = .result
        } else if !pose.step.isEmpty {
            begin()
            rounds = Array(rounds.drop { $0.step != pose.step })
        }
    }

    @ViewBuilder private var result: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack(spacing: 20) {
                    ForEach(cards) { _ in
                        Circle().fill(Color.glow).overlay(Circle().strokeBorder(Color.halo, lineWidth: 3))
                            .frame(width: 56, height: 56).shadow(color: .glow.opacity(0.7), radius: 20)
                    }
                }
                .padding(.top, 40).padding(.bottom, 8).accessibilityHidden(true)
                Text("Đã thuộc \(cards.count) cụm").font(.title(32)).foregroundStyle(Color.snow)
                Text("Sau 3 ngày, app hỏi lại và bạn phải tự gõ.").font(.system(size: 16)).foregroundStyle(Color.mist)
                    .multilineTextAlignment(.center)
                VStack(spacing: 0) {
                    ForEach(cards) { c in
                        PictureRow(card: c) { note(missed[c.id] ?? 0) }
                        if c.id != cards.last?.id { Divider().overlay(Color.rule).padding(.horizontal, 16) }
                    }
                }
                .padding(.vertical, 4).panel(dense: true)
            }
        }
        .scrollIndicators(.hidden).shadowRoom().scrollBounceBehavior(.basedOnSize)
        if !rest.isEmpty {
            let next = Array(rest.prefix(3))
            Button("Học \(next.count) cụm \(next.count == rest.count ? "còn lại" : "tiếp theo")") {
                cards = next
                at = 0
                stage = .cards
            }
            .buttonStyle(GoldButton())
        }
        Button { flashing = true } label: { Text("Ôn bằng flashcard").frame(maxWidth: .infinity) }.buttonStyle(QuietButton())
    }

    private func note(_ times: Int) -> some View {
        Label(times == 0 ? "Nhớ ngay lần đầu" : times < Self.weak ? "Hỏi lại \(times) lần" : "Hỏi lại \(times) lần, thêm vào Hay quên",
              systemImage: times == 0 ? "checkmark.circle" : "arrow.triangle.2.circlepath")
            .font(.system(size: 14)).foregroundStyle(times == 0 ? Color.good : .gold)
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
                        // Câu ví dụ dài hơn cụm, nên lúc đọc câu thì nhường chỗ cho chữ.
                        if !sentence { Banner(id: card.id, height: 150) }
                        status.frame(minHeight: !sentence && Picture.has(card.id) ? 60 : 120)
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
                    if let scored, !scored.ok || scored.advised {
                        Advice(score: scored, title: "Chưa đạt, đọc lại nhé", note: "Sửa những âm này trước.") { Voice.say($0) }
                    }
                }
                .frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            .scrollIndicators(.hidden).shadowRoom()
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
                    .foregroundStyle(Color.ink).frame(width: 76, height: 76).background(Color.glow, in: .circle)
                    .shadow(color: .glow.opacity(listening ? 0.8 : 0.3), radius: listening ? 28 : 12)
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
        let target = Grader.target(card.id, sentence: sentence ? card.exampleNo ?? 1 : 0)
        if let target { Task { _ = await Voice.melody(target.text, ipa: target.ipa, saved: true) } }
        tape.start(long: sentence) { audio in
            grading = true
            Task {
                if let target, let p = await Grader.shared.grade(audio, text: target.text, ipa: target.ipa, sample: await Voice.melody(target.text, ipa: target.ipa, saved: true)) {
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
        let fixes = text.split(separator: " ").prefix(3).map {
            Pronunciation.Fix(word: String($0), ipa: "ʒ", score: 22, tip: "Rung cổ họng, môi hơi tròn, giữ hơi dài một chút.", said: "Bạn đọc thành /z/.")
        }
        return Pronunciation(ok: false, score: 41, words: words, problem: "", fixes: fixes)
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
        problem: "",
        fixes: [.init(word: "conclusion", ipa: "ʒ", score: 22, tip: "Rung cổ họng, môi hơi tròn, giữ hơi dài một chút.", said: "Bạn đọc thành /z/."),
                .init(word: "conclusion", ipa: "l", score: 64, tip: "Đầu lưỡi chạm sau răng trên, giữ một chút rồi thả.")])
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
            plain.foregroundColor = .snow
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

/// Ôn các cụm đến hạn, mỗi lượt khoảng năm cụm hỏi xen kẽ. Cụm nào đúng liền ba lần thì xong. Quên thì lùi một mốc.
struct ReviewView: View {
    /// Câu kế tiếp do lõi chọn, kèm các cụm còn phải hỏi.
    private struct Turn: Decodable {
        let queue: [String]
        let card: Card?
        let round: Round?
    }

    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    /// Không tự mở bàn phím khi chụp ảnh kiểm tra.
    var still = false
    /// Các cụm vừa ôn xong, có thì hiện kết quả.
    @State var ended: [Card] = []
    @State var missed: Set<String> = []
    @State private var turn: Turn?
    /// Mọi cụm của lượt này, theo thứ tự được hỏi.
    @State private var group: [String] = []
    @State private var asked = 0

    var body: some View {
        VStack(spacing: 20) {
            if !ended.isEmpty {
                StudyHeader(title: "Kết quả") { dismiss() }
                result
            } else if let turn, let card = turn.card, let round = turn.round {
                StudyHeader(title: round.title) { dismiss() } trailing: { streak(card.streak) }
                StepBar(done: group.count - turn.queue.count, total: group.count, name: "cụm")
                asking(round, card).id(asked)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.cream)
        .night()
        .onAppear { if ended.isEmpty, turn == nil { begin() } }
    }

    private func streak(_ count: Int) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<3) { i in
                Circle().fill(i < count ? Color.gold : Color.lamp)
                    .overlay(Circle().strokeBorder(Color.dim, lineWidth: 1)).frame(width: 10, height: 10)
            }
        }
        .accessibilityElement().accessibilityLabel("Đúng \(count) trên 3 lần")
    }

    @ViewBuilder private func asking(_ round: Round, _ card: Card) -> some View {
        if let item = round.item {
            ChooseRound(round: round, item: item, again: LessonView.again, onAnswer: record) { _ in next() }
        } else {
            TypeRound(card: card, round: round, again: LessonView.again, still: still, onAnswer: record) { _ in next() }
        }
    }

    private func begin() {
        ended = []
        missed = []
        group = []
        turn = nil
        next()
    }

    /// Ghi ngay lúc trả lời, để thoát giữa chừng không bỏ qua được một lần sai.
    private func record(_ right: Bool) {
        guard let id = turn?.card?.id else { return }
        if !right { missed.insert(id) }
        Core.run("answer", ["id": id, "choice": right ? id : "", "widget": false])
    }

    private func next() {
        let args: [String: Any] = ["queue": turn?.queue ?? [], "last": turn?.card?.id ?? "", "salt": Int.random(in: 0..<1_000_000)]
        guard let t: Turn = Core.call("review", args), !t.queue.isEmpty else { return finish() }
        group += t.queue.filter { !group.contains($0) }
        turn = t
        asked += 1
    }

    private func finish() {
        model.change("today")
        let library = model.library()
        ended = group.compactMap { id in library.first { $0.id == id } }
        // Cụm đã được ôn hết ở widget hoặc máy khác thì không còn gì để hỏi.
        if ended.isEmpty { dismiss() }
    }

    @ViewBuilder private var result: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text("Đã ôn \(ended.count) cụm").font(.title(32)).foregroundStyle(Color.snow).padding(.top, 40)
                Text(missed.isEmpty ? "Bạn nhớ hết các cụm này." : "Cụm bị quên lùi một mốc và được hỏi lại sớm.")
                    .font(.system(size: 16)).foregroundStyle(Color.mist).multilineTextAlignment(.center)
                VStack(spacing: 0) {
                    ForEach(ended) { c in
                        PictureRow(card: c) { note(c) }
                        if c.id != ended.last?.id { Divider().overlay(Color.rule).padding(.horizontal, 16) }
                    }
                }
                .padding(.vertical, 4).panel(dense: true)
            }
        }
        .scrollIndicators(.hidden).shadowRoom().scrollBounceBehavior(.basedOnSize)
        if !model.today.due.isEmpty {
            Button("Ôn tiếp, còn \(model.today.due.count) cụm", action: begin).buttonStyle(GoldButton())
        }
        Button { dismiss() } label: { Text("Về Hôm nay").frame(maxWidth: .infinity) }.buttonStyle(QuietButton())
    }

    private func note(_ card: Card) -> some View {
        let forgot = missed.contains(card.id)
        let name = forgot ? "Vừa quên" : rankNames[min(card.rank, rankNames.count - 1)]
        return Label(card.daysLeft > 0 ? "\(name), hỏi lại sau \(card.daysLeft) ngày" : name,
                     systemImage: forgot ? "arrow.triangle.2.circlepath" : "checkmark.circle")
            .font(.system(size: 14)).foregroundStyle(forgot ? Color.gold : .good)
    }
}
