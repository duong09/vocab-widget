import SwiftUI

/// Một vòng trắc nghiệm của phần học từ. Đáp án đổi chỗ mỗi lần hỏi lại.
struct ChooseRound: View {
    let item: QuizItem
    let onNext: (Bool) -> Void
    @State private var options: [Choice]
    @State private var picked: String?
    @State private var checked: Bool

    /// `shown` chỉ dùng khi chụp ảnh kiểm tra.
    init(item: QuizItem, shown: Bool? = nil, onNext: @escaping (Bool) -> Void) {
        self.item = item
        self.onNext = onNext
        _options = State(initialValue: item.options.shuffled())
        _picked = State(initialValue: shown.flatMap { $0 ? item.answer : item.options.first { $0.id != item.answer }?.id })
        _checked = State(initialValue: shown != nil)
    }

    var body: some View {
        VStack(spacing: 16) {
            Text(item.title).font(.system(size: 21, weight: .bold)).foregroundStyle(Color.gold).multilineTextAlignment(.center)
            QuizSingle(item: item, options: options, picked: $picked, checked: $checked,
                       go: picked == item.answer ? "Vòng tiếp theo" : "Tiếp, vòng này sẽ hỏi lại", onNext: onNext)
        }
    }
}

/// Vòng tự gõ lại cụm từ trí nhớ. Sai thì xem đáp án rồi gõ lại, đúng mới qua.
struct TypeRound: View {
    let card: Card
    let onDone: () -> Void
    @State private var text = ""
    @State private var result: Bool?
    @State private var hinted = false
    @FocusState private var typing: Bool

    private struct Reply: Decodable { let correct: Bool }

    init(card: Card, text: String = "", result: Bool? = nil, hinted: Bool = false, onDone: @escaping () -> Void) {
        self.card = card
        self.onDone = onDone
        _text = State(initialValue: text)
        _result = State(initialValue: result)
        _hinted = State(initialValue: hinted)
    }

    /// Chữ đầu của mỗi từ, các chữ còn lại là gạch dưới.
    private var hint: String {
        card.text.split(separator: " ").map { w in
            String(w.prefix(1)) + w.dropFirst().map { $0.isLetter ? " _" : " \($0)" }.joined()
        }
        .joined(separator: "    ")
    }

    private var edge: Color { result == nil ? Color(hex: 0x46638D) : result == true ? .good : .bad }

    var body: some View {
        VStack(spacing: 16) {
            Text("Tự gõ lại cụm này").font(.system(size: 21, weight: .bold)).foregroundStyle(Color.gold)
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 8) {
                        Text(card.vi).font(.system(size: 26, weight: .bold)).foregroundStyle(.white)
                        Text(card.en).font(.system(size: 16)).foregroundStyle(Color.mist)
                    }
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 88)
                    TextField("Gõ cụm tiếng Anh", text: $text)
                        .font(.system(size: 20, weight: .semibold)).multilineTextAlignment(.center)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.asciiCapable)
                        .submitLabel(.done).focused($typing).disabled(result != nil).onSubmit(check)
                        .padding(.horizontal, 16).frame(minHeight: 60)
                        .background(Color(hex: 0x112B4B), in: .rect(cornerRadius: 18))
                        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(edge, lineWidth: 1.5))
                    if result == nil {
                        if hinted {
                            Text(hint).font(.system(size: 18, weight: .semibold, design: .monospaced)).foregroundStyle(Color.gold)
                                .multilineTextAlignment(.center).accessibilityLabel("Gợi ý chữ đầu của mỗi từ")
                        } else {
                            Button("Gợi ý chữ đầu") { hinted = true }.buttonStyle(QuietButton())
                        }
                    }
                }
                .modifier(QuizFrame())
            }
            .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
            if let result {
                HStack(spacing: 14) {
                    Moon(happy: result)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(result ? "Chính xác!" : "Chưa đúng, cố lên!").font(.system(size: 17, weight: .bold)).foregroundStyle(result ? Color.good : .bad)
                        Text(result ? "Bạn đã tự nhớ ra cụm này." : "Đáp án là “\(card.text)”. Xem kỹ rồi gõ lại nhé.")
                            .font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14).panel()
            }
            Button(result == nil ? "Kiểm tra" : result == true ? (card.mute == true ? "Hoàn thành" : "Sang vòng phát âm") : "Gõ lại") {
                switch result {
                case nil: check()
                case true?: onDone()
                default:
                    text = ""
                    result = nil
                    typing = true
                }
            }
            .buttonStyle(GoldButton())
            .disabled(result == nil && text.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func check() {
        guard result == nil, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        typing = false
        let r: Reply? = Core.call("typed", ["id": card.id, "text": text])
        withAnimation(.snappy) { result = r?.correct ?? false }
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
