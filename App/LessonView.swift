import SwiftUI

/// Học một cụm: xem thẻ, chọn nghĩa, đọc, đặt câu. Đủ ba bài thì cụm thành "Mới thuộc".
struct LessonView: View {
    enum Stage { case card, meaning, speak, write, result }

    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State var card: Card
    @State var stage = Stage.card

    var body: some View {
        VStack(spacing: 20) {
            header
            if stage != .card { StepMarks(steps: card.steps, waiting: card.waiting, current: current) }
            switch stage {
            case .card:
                ScrollView { CardBody(card: card) }.scrollIndicators(.hidden)
                Button("Bắt đầu kiểm tra") { stage = next(after: -1) }.buttonStyle(GoldButton())
            case .meaning:
                QuestionView(card: card, form: "meaning") { record(0, $0) } onContinue: { stage = next(after: 0) }
            case .speak:
                SpeakView(card: card) { record(1, $0) } onContinue: { stage = next(after: 1) }
            case .write:
                WriteView(card: card) { refresh() } onContinue: { stage = .result }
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

    private var current: Int { stage == .meaning ? 0 : stage == .speak ? 1 : stage == .write ? 2 : -1 }

    private var header: some View {
        HStack {
            Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44) }
                .accessibilityLabel("Thoát")
            Spacer()
            Text(["Cụm mới", "Nghĩa", "Phát âm", "Đặt câu", "Kết quả"][stage == .card ? 0 : stage == .result ? 4 : current + 1])
                .font(.system(size: 16, weight: .semibold))
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .foregroundStyle(Color.cream)
    }

    /// Bài kế tiếp chưa đạt.
    private func next(after step: Int) -> Stage {
        for (i, s) in [Stage.meaning, .speak, .write].enumerated() where i > step && !card.steps[i] { return s }
        return .result
    }

    private func record(_ step: Int, _ ok: Bool) {
        model.change("step", ["id": card.id, "step": step, "ok": ok])
        refresh()
    }

    private func refresh() {
        model.reload()
        if let c = model.card(card.id) { card = c }
    }

    private var result: some View {
        let passed = card.rank > 0
        let title = passed ? "Đã thuộc" : card.waiting ? "Chờ chấm" : "Chưa đủ ba bài"
        let text =
            passed ? "Sau 3 ngày, app sẽ hỏi lại xem bạn còn nhớ không."
            : card.waiting ? "Câu của bạn đã lưu. App sẽ chấm khi mở lại lúc có mạng."
            : "Bài chưa đạt được giữ lại, bạn làm tiếp lúc nào cũng được."
        return VStack(spacing: 14) {
            Spacer()
            Circle().fill(passed ? Color.gold : Color(hex: 0x13294A))
                .overlay(Circle().strokeBorder(Color(hex: passed ? 0xFFE3A3 : 0x7F90AC), lineWidth: 4))
                .frame(width: 110, height: 110)
                .shadow(color: passed ? .gold.opacity(0.8) : .clear, radius: 50)
                .padding(.bottom, 16)
            Text(title).font(.title(36)).foregroundStyle(.white)
            Text(card.text).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.gold)
            Text(text).font(.system(size: 16)).foregroundStyle(Color.mist).multilineTextAlignment(.center)
            Spacer()
            if !passed && !card.waiting {
                Button("Làm lại bài chưa đạt") { stage = next(after: -1) }.buttonStyle(GoldButton())
            } else if let c = model.today.new.first(where: { $0.rank == 0 && !$0.waiting && $0.id != card.id }) {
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

struct StepMarks: View {
    let steps: [Bool]
    let waiting: Bool
    let current: Int

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Array(["Nghĩa", "Phát âm", "Đặt câu"].enumerated()), id: \.0) { i, name in
                let wait = i == 2 && waiting
                VStack(spacing: 6) {
                    Image(systemName: steps[i] ? "checkmark.circle.fill" : wait ? "clock.fill" : i == current ? "circle.inset.filled" : "circle")
                        .font(.system(size: 24))
                        .foregroundStyle(steps[i] || i == current ? Color.gold : wait ? Color(hex: 0x7FB0EE) : Color(hex: 0x7F90AC))
                    Text(name).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.mist)
                }
                .frame(maxWidth: .infinity)
            }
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

/// Đọc cụm rồi đọc cả câu. iPhone nghe ra đúng thì đạt.
struct SpeakView: View {
    let card: Card
    let onResult: (Bool) -> Void
    let onContinue: () -> Void
    @StateObject private var ear = Ear()
    @State private var sentence = false
    @State private var verdict: Verdict?

    struct Verdict: Decodable {
        let ok: Bool
        let missing: [String]
    }

    private var target: String { sentence ? card.example : card.text }

    var body: some View {
        VStack(spacing: 14) {
            Text(sentence ? "Lần 2: đọc cả câu" : "Lần 1: đọc cụm từ").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.mist)
            Text(target).font(.title(sentence ? 26 : 36)).foregroundStyle(.white).multilineTextAlignment(.center)
            if !sentence { Text(card.ipa).font(.system(size: 16)).foregroundStyle(Color(hex: 0xE0B568)) }
            HStack(spacing: 12) {
                Button("Nghe mẫu") { Voice.say(target) }
                Button("Nghe chậm") { Voice.say(target, slow: true) }
            }
            .buttonStyle(QuietButton()).disabled(ear.listening)
            Spacer()
            if let verdict {
                VStack(spacing: 6) {
                    Text(verdict.ok ? "iPhone nghe đúng rồi" : "iPhone chưa nghe ra đúng")
                        .font(.system(size: 18, weight: .bold)).foregroundStyle(verdict.ok ? Color.good : .bad)
                    if !verdict.ok {
                        Text(ear.heard.isEmpty ? "iPhone không nghe thấy gì." : "iPhone nghe thành: “\(ear.heard)”")
                        if !verdict.missing.isEmpty, !ear.heard.isEmpty { Text("Đọc rõ hơn: \(verdict.missing.joined(separator: ", "))") }
                    }
                }
                .font(.system(size: 16)).foregroundStyle(Color.mist).multilineTextAlignment(.center)
            } else if ear.listening {
                Text(ear.heard.isEmpty ? "Đang nghe…" : ear.heard).font(.system(size: 17)).foregroundStyle(Color.mist)
            }
            if let problem = ear.problem {
                Text(problem).font(.system(size: 15)).foregroundStyle(Color.bad).multilineTextAlignment(.center)
            }
            Spacer()
            if verdict?.ok == true {
                Button(sentence ? "Tiếp tục" : "Đọc cả câu") {
                    if sentence {
                        onContinue()
                    } else {
                        sentence = true
                        verdict = nil
                    }
                }
                .buttonStyle(GoldButton())
            } else {
                Button { ear.listening ? ear.finish() : listen() } label: {
                    Image(systemName: ear.listening ? "stop.fill" : "mic.fill").font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(Color.ink).frame(width: 84, height: 84).background(Color.gold, in: .circle)
                }
                .accessibilityLabel(ear.listening ? "Dừng" : "Bấm để đọc")
                Button("Để sau, sang bài đặt câu", action: onContinue)
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.gold).frame(minHeight: 44)
            }
        }
        .onDisappear { ear.cancel() }
    }

    private func listen() {
        Voice.stop()
        verdict = nil
        ear.start { heard in
            verdict = Core.call("speech", ["expected": target, "heard": heard, "sentence": sentence])
            if sentence, verdict?.ok == true { onResult(true) }
        }
    }
}

/// Tự đặt một câu. Có khóa Gemini thì chấm ngữ pháp và ngữ cảnh, không có thì chỉ kiểm trên máy.
struct WriteView: View {
    let card: Card
    let onChange: () -> Void
    let onContinue: () -> Void
    @State private var text = ""
    @State private var busy = false
    @State private var message = ""
    @State private var fixed = ""
    @State private var state = 0  // 0 đang viết, 1 đạt, 2 chưa đạt, 3 chờ chấm
    @FocusState private var focused: Bool

    private struct Check: Decodable {
        let ok: Bool
        let reason: String
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Viết một câu của bạn có dùng").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.mist)
            Text(card.text).font(.title(32)).foregroundStyle(.white)
            Text(card.vi).font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.gold)
            TextField("Câu tiếng Anh của bạn", text: $text, axis: .vertical)
                .font(.system(size: 18)).lineLimit(3...5).focused($focused)
                .autocorrectionDisabled().textInputAutocapitalization(.sentences)
                .padding(16).background(Color(hex: 0x14253F), in: .rect(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color(hex: 0x46638D), lineWidth: 1.5))
                .disabled(busy || state == 1 || state == 3)
            Text(Gemini.key == nil
                ? "Chưa có khóa Gemini trong Cài đặt, nên app chỉ kiểm câu có dùng cụm hay không, chưa chấm ngữ pháp."
                : "Câu này được gửi tới Gemini để chấm. Đừng ghi tên thật của con hay thông tin riêng.")
                .font(.system(size: 13)).foregroundStyle(Color(hex: 0xB4C0D2))
            if !message.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(state == 1 ? "Đạt" : state == 3 ? "Chờ chấm" : "Chưa đạt")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(state == 1 ? Color.good : state == 3 ? Color(hex: 0x7FB0EE) : .bad)
                    Text(message)
                    if !fixed.isEmpty { Text("Gợi ý: \(fixed)").foregroundStyle(Color.gold) }
                }
                .font(.system(size: 16)).frame(maxWidth: .infinity, alignment: .leading).padding(16).panel()
            }
            Spacer()
            if state == 1 || state == 3 {
                Button("Tiếp tục", action: onContinue).buttonStyle(GoldButton())
            } else {
                Button(busy ? "Đang chấm…" : state == 2 ? "Chấm lại" : "Chấm câu") { Task { await grade() } }
                    .buttonStyle(GoldButton())
                    .disabled(busy || text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .contentShape(.rect)
        .onTapGesture { focused = false }
    }

    private func grade() async {
        focused = false
        fixed = ""
        guard let c: Check = Core.call("check", ["id": card.id, "text": text]) else { return }
        guard c.ok else { return show(2, c.reason) }
        guard Gemini.key != nil else {
            finish(true)
            return show(1, "Câu có dùng đúng cụm. Ngữ pháp chưa được chấm.")
        }
        busy = true
        let outcome = await Gemini.grade(card: card, sentence: text)
        busy = false
        switch outcome {
        case .graded(let v):
            if v.pass { finish(true) }
            fixed = v.pass ? "" : v.fixed
            show(v.pass ? 1 : 2, v.reason)
        case .later(let why):
            Core.run("wait", ["id": card.id, "text": text])
            onChange()
            show(3, why)
        case .badKey(let why):
            show(2, why)
        }
    }

    private func finish(_ ok: Bool) {
        Core.run("step", ["id": card.id, "step": 2, "ok": ok])
        onChange()
    }

    private func show(_ s: Int, _ m: String) {
        state = s
        message = m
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
