import SwiftUI

/// Một vòng hỏi do lõi chọn. `line` là câu có chỗ trống, `full` là câu đủ, `hint` là câu dịch.
struct Round: Decodable {
    let id, step, line, full, hint: String
    /// Bốn đáp án, chỉ có ở vòng chọn cụm.
    let item: QuizItem?

    var title: String {
        switch step {
        case "choose": "Chọn cụm đúng"
        case "fill": "Điền vào câu"
        case "recall": "Nhớ lại cả cụm"
        default: "Phát âm"
        }
    }
}

/// Chọn cụm hợp với câu giữa các cụm dễ nhầm. Chạm là trả lời luôn. Chọn sai thì xem hai cụm khác nhau ở đâu.
struct ChooseRound: View {
    @EnvironmentObject private var model: Model
    let round: Round
    let item: QuizItem
    /// Chữ trên nút khi trả lời sai.
    let again: String
    let onAnswer: (Bool) -> Void
    let onNext: (Bool) -> Void
    @State private var options: [Choice]
    @State private var picked: String?
    /// Cụm đúng và cụm vừa chọn nhầm, để so nghĩa.
    @State private var pair: [Card] = []

    /// `shown` chỉ dùng khi chụp ảnh kiểm tra.
    init(round: Round, item: QuizItem, again: String, shown: Bool? = nil, onAnswer: @escaping (Bool) -> Void = { _ in }, onNext: @escaping (Bool) -> Void) {
        self.round = round
        self.item = item
        self.again = again
        self.onAnswer = onAnswer
        self.onNext = onNext
        _options = State(initialValue: item.options.shuffled())
        _picked = State(initialValue: shown.flatMap { $0 ? item.answer : item.options.first { $0.id != item.answer }?.id })
    }

    private static let reply = "loi-bao"
    private var right: Bool { picked == item.answer }

    var body: some View {
        VStack(spacing: 16) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(gap(round.line)).font(.title(24)).foregroundStyle(Color.snow)
                            Text(round.hint).font(.system(size: 15)).foregroundStyle(Color.mist)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                        VStack(spacing: 12) { ForEach(options) { OptionButton(choice: $0, answer: item.answer, picked: picked, pick: pick) } }
                        if picked != nil { feedback.id(Self.reply) }
                    }
                    .modifier(QuizFrame())
                }
                .scrollIndicators(.hidden).shadowRoom().scrollBounceBehavior(.basedOnSize)
                // Lời báo có tranh nên dài, máy nhỏ phải cuộn mới thấy hết.
                .onChange(of: picked) { withAnimation(.snappy) { reader.scrollTo(Self.reply, anchor: .bottom) } }
            }
            Button(picked == nil ? "Chọn một cụm" : right ? "Tiếp tục" : again) { onNext(right) }
                .buttonStyle(GoldButton()).disabled(picked == nil)
        }
        .onAppear { if picked != nil { compare() } }
    }

    @ViewBuilder private var feedback: some View {
        if right {
            Feedback(title: "Chính xác!", color: .good) { PairLine(id: item.answer, text: Text(round.full)) }
        } else {
            Feedback(title: "Chưa đúng, hai cụm dễ nhầm", color: .bad, happy: false) {
                ForEach(pair) { c in
                    PairLine(id: c.id, text: Text("\(Text(c.text).bold()): \(c.vi.prefix(1).lowercased() + c.vi.dropFirst())"))
                }
            }
        }
    }

    private func pick(_ id: String) {
        guard picked == nil else { return }
        withAnimation(.snappy) { picked = id }
        compare()
        onAnswer(id == item.answer)
    }

    private func compare() {
        guard !right else { return }
        let library = model.library()
        pair = [picked, item.answer].compactMap { id in library.first { $0.id == id } }
    }
}

/// Một dòng trong lời báo, kèm tranh của cụm. Tranh chỉ hiện sau khi trả lời, để không lộ đáp án.
private struct PairLine: View {
    let id: String
    let text: Text

    var body: some View {
        HStack(spacing: 12) {
            if Picture.has(id) { Picture(id: id, radius: 12).frame(width: 72, height: 58) }
            text
        }
    }
}

/// Một đáp án. Chọn xong thì đáp án đúng xanh, đáp án chọn sai đỏ, kèm dấu để không chỉ dựa vào màu.
struct OptionButton: View {
    let choice: Choice
    let answer: String
    let picked: String?
    var centered = false
    let pick: (String) -> Void

    private var good: Bool { picked != nil && choice.id == answer }
    private var bad: Bool { picked == choice.id && !good }

    var body: some View {
        Button { pick(choice.id) } label: {
            HStack(spacing: 8) {
                Text(choice.text).font(.system(size: 17, weight: .semibold)).multilineTextAlignment(centered ? .center : .leading)
                    .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
                if good || bad {
                    Image(systemName: good ? "checkmark" : "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(good ? Color.good : .bad)
                }
            }
            .padding(.horizontal, centered ? 10 : 18).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 58, maxHeight: centered ? .infinity : nil)
            .background(good ? Color.goodBack : bad ? Color.badBack : Color.field, in: .rect(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(good ? Color.good : bad ? .bad : .edge, lineWidth: good || bad ? 1.5 : 1))
            .contentShape(.rect)
        }
        // Không dùng `disabled`, vì chữ của đáp án đúng và sai sẽ bị mờ đi.
        .buttonStyle(.plain).allowsHitTesting(picked == nil)
        .accessibilityValue(good ? "Đáp án đúng" : bad ? "Bạn chọn sai" : "")
    }
}

/// Tự gõ cụm: điền vào câu, hoặc nhớ lại cả cụm từ nghĩa tiếng Việt. Sai đúng một chữ cái thì được sửa, không tính là quên.
struct TypeRound: View {
    enum Outcome { case right, near, wrong }

    let card: Card
    let round: Round
    let again: String
    let onAnswer: (Bool) -> Void
    let onNext: (Bool) -> Void
    @State private var text: String
    @State private var outcome: Outcome?
    @State private var hinted = false
    @FocusState private var typing: Bool
    private let still: Bool

    private struct Reply: Decodable { let correct, near: Bool }

    /// `text` và `outcome` chỉ dùng khi chụp ảnh kiểm tra, `still` là không tự mở bàn phím.
    init(card: Card, round: Round, again: String, text: String = "", outcome: Outcome? = nil, still: Bool = false,
         onAnswer: @escaping (Bool) -> Void = { _ in }, onNext: @escaping (Bool) -> Void) {
        self.card = card
        self.round = round
        self.again = again
        self.still = still
        self.onAnswer = onAnswer
        self.onNext = onNext
        _text = State(initialValue: text)
        _outcome = State(initialValue: outcome)
    }

    private var filling: Bool { round.step == "fill" }
    private var empty: Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }
    private var edge: Color {
        switch outcome {
        case nil: typing ? .gold : .edge
        case .right?: .good
        case .near?: .gold
        case .wrong?: .bad
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            ScrollView {
                VStack(spacing: 16) {
                    // Lúc gõ thì tranh thấp lại, để bàn phím không che ô nhập.
                    Banner(id: card.id, height: typing ? 104 : 176)
                    prompt
                    field
                    if outcome == nil { HintButton(text: card.text, shown: $hinted) }
                }
                .modifier(QuizFrame())
                feedback.padding(.top, 16)
            }
            .scrollIndicators(.hidden).shadowRoom().scrollBounceBehavior(.basedOnSize)
            Button(button, action: go).buttonStyle(GoldButton()).disabled(outcome == nil && empty)
        }
        .animation(.snappy, value: typing)
        .onAppear { if !still, outcome == nil { typing = true } }
    }

    private var prompt: some View {
        VStack(alignment: .leading, spacing: 8) {
            if filling {
                Text(gap(round.line)).font(.title(24)).foregroundStyle(Color.snow)
                Text(round.hint).font(.system(size: 15)).foregroundStyle(Color.mist)
            } else {
                Text(card.vi).font(.title(28)).foregroundStyle(Color.snow)
                Text(card.en).font(.system(size: 15)).foregroundStyle(Color.mist)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
    }

    private var field: some View {
        Group {
            if outcome == nil {
                TextField("Gõ cụm tiếng Anh", text: $text)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.asciiCapable)
                    .submitLabel(.done).focused($typing).onSubmit(check)
            } else {
                Text(marked)
            }
        }
        .font(.system(size: 20, weight: .semibold)).multilineTextAlignment(.center)
        .padding(.horizontal, 16).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 60)
        .background(Color.field, in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(edge, lineWidth: 1.5))
    }

    /// Chữ vừa gõ, từ nào không có trong đáp án thì đỏ và gạch chân.
    private var marked: AttributedString {
        let known = Set("\(card.text) \(filling ? round.full : "")".lowercased().split { !$0.isLetter && $0 != "'" && $0 != "-" })
        var out = AttributedString()
        for (i, w) in text.split(separator: " ").enumerated() {
            if i > 0 { out += AttributedString(" ") }
            var part = AttributedString(String(w))
            if outcome != .right, !known.contains(where: { $0 == w.lowercased() }) {
                part.foregroundColor = .bad
                part.underlineStyle = .single
            }
            out += part
        }
        return out
    }

    @ViewBuilder private var feedback: some View {
        switch outcome {
        case nil: EmptyView()
        case .right?: Feedback(title: "Chính xác!", color: .good) { Text(filling ? round.full : "Bạn đã tự nhớ ra cụm này.") }
        case .near?: Feedback(title: "Gần đúng, sai một chữ", color: .gold) { Text("Bạn đã nhớ ra cụm. Sửa lại chính tả rồi kiểm tra lần nữa.") }
        case .wrong?:
            Feedback(title: "Chưa đúng, cố lên!", color: .bad, happy: false) {
                Text("Đáp án là “\(card.text)”: \(card.vi.prefix(1).lowercased() + card.vi.dropFirst()).")
                if filling { Text(round.full) }
            }
        }
    }

    private var button: String {
        switch outcome {
        case nil: "Kiểm tra"
        case .right?: "Tiếp tục"
        case .near?: "Sửa lại"
        case .wrong?: again
        }
    }

    private func go() {
        switch outcome {
        case nil: check()
        case .right?: onNext(true)
        case .wrong?: onNext(false)
        case .near?:
            outcome = nil
            typing = true
        }
    }

    private func check() {
        guard outcome == nil, !empty else { return }
        typing = false
        let r: Reply? = Core.call("typed", ["id": card.id, "text": text, "full": filling ? round.full : ""])
        let now: Outcome = r?.correct == true ? .right : r?.near == true ? .near : .wrong
        withAnimation(.snappy) { outcome = now }
        if now != .near { onAnswer(now == .right) }
    }
}

/// Phần phát âm: đọc cụm, hoặc chọn đọc cả câu ví dụ. Hai phần chấm điểm như nhau.
struct SpeakStep: View {
    let card: Card
    @State var sentence = false
    var sample = false
    /// Cụm đã đạt thì được đi tiếp, kể cả khi đang luyện câu ví dụ.
    var done = false
    var onPass: () -> Void = {}
    var onContinue: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            if card.exampleMute != true {
                Picker("Phần luyện đọc", selection: $sentence) {
                    Text("Cụm từ").tag(false)
                    Text("Câu ví dụ").tag(true)
                }
                .pickerStyle(.segmented)
            }
            SpeakView(card: card, sentence: sentence, sample: sample, done: done, onPass: { if !sentence { onPass() } }, onContinue: onContinue)
                .id(sentence)
        }
    }
}

/// Luyện phát âm tự do từ thẻ cụm từ, không tính vào phần học từ.
struct SpeakPractice: View {
    let card: Card
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Thoát")
                Spacer()
                Text("Luyện phát âm").font(.system(size: 16, weight: .semibold))
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            SpeakStep(card: card)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.cream)
        .night()
        .onDisappear { Voice.stop() }
    }
}
