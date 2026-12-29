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
    private static let again = "Tiếp, cụm này sẽ hỏi lại"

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

/// Kiểm tra mốc trong app: tự nhớ lại cụm, chọn giữa các cụm dễ nhầm, rồi điền vào câu. Đúng liền ba lần thì lên mốc.
struct MilestoneView: View {
    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State private var card: Card
    @State private var round: Round?
    @State private var asked = 0
    @State private var count: Int
    @State private var pending = 0
    @State private var advanced = false
    @State private var finished = false
    /// Không tự mở bàn phím khi chụp ảnh kiểm tra.
    private let still: Bool

    init(card: Card, still: Bool = false) {
        self.still = still
        _card = State(initialValue: card)
        _count = State(initialValue: card.streak)
        _round = State(initialValue: Self.ask(card, card.streak))
    }

    private static func ask(_ card: Card, _ count: Int) -> Round? {
        Core.call("review", ["id": card.id, "count": count, "salt": Int.random(in: 0..<1_000_000)])
    }

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44) }
                    .accessibilityLabel("Thoát")
                Spacer()
                HStack(spacing: 8) {
                    ForEach(0..<3) { i in
                        Circle().fill(i < count ? Color.gold : Color.lamp)
                            .overlay(Circle().strokeBorder(Color.dim, lineWidth: 1.5)).frame(width: 18, height: 18)
                    }
                }
                .accessibilityElement().accessibilityLabel("Đúng \(count) trên 3 lần")
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .foregroundStyle(Color.cream)
            if finished {
                ending
            } else if let round {
                Text(round.title).font(.system(size: 21, weight: .bold)).foregroundStyle(Color.gold)
                Group {
                    if let item = round.item {
                        ChooseRound(round: round, item: item, again: "Tiếp tục", onAnswer: record, onNext: next)
                    } else {
                        TypeRound(card: card, round: round, again: "Tiếp tục", still: still, onAnswer: record, onNext: next)
                    }
                }
                .id(asked)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.cream)
        .night()
    }

    @ViewBuilder private var ending: some View {
        Spacer()
        Text(rankNames[min(card.rank, rankNames.count - 1)]).font(.title(34)).foregroundStyle(Color.snow)
        Text(card.text).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.gold)
        Text(advanced ? "Đúng 3 lần liên tiếp nên cụm lên mốc mới." : "Hôm nay cụm này đã đủ 3 lần đúng.")
            .foregroundStyle(Color.mist)
        Spacer()
        if let c = model.today.due.first(where: { $0.id != card.id }) {
            Button("Cụm tiếp theo") {
                card = c
                finished = false
                ask(c.streak)
            }
            .buttonStyle(GoldButton())
        }
        Button("Về Hôm nay") { dismiss() }.buttonStyle(QuietButton())
    }

    private func ask(_ streak: Int) {
        count = streak
        round = Self.ask(card, streak)
        asked += 1
    }

    /// Ghi ngay lúc trả lời, để thoát giữa chừng không bỏ qua được một lần sai.
    private func record(_ right: Bool) {
        let a: Answer? = Core.call("answer", ["id": card.id, "choice": right ? card.id : "", "widget": false])
        advanced = a?.advanced ?? false
        pending = a?.count ?? 0
    }

    private func next(_: Bool) {
        guard pending >= 3 else { return ask(pending) }
        count = pending
        model.change("today")
        if let c = model.card(card.id) { card = c }
        finished = true
    }
}
