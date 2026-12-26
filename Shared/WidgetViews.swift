import AppIntents
import SwiftUI

/// Câu ví dụ có cụm được tô đậm, nếu cụm xuất hiện nguyên dạng.
func highlighted(_ card: Card, color: Color) -> AttributedString {
    var s = AttributedString(card.example)
    if let r = s.range(of: card.text, options: .caseInsensitive) {
        s[r].foregroundColor = color
        s[r].inlinePresentationIntent = .stronglyEmphasized
    }
    return s
}

/// Widget cỡ lớn ở Màn hình chính: toàn bộ thông tin trong một khung.
struct LargeCard: View {
    let entry: Entry

    private var card: Card { entry.card }

    private var note: (String, Color) {
        if entry.asking { return ("Câu hỏi", .mist) }
        guard entry.answered else { return (card.kind, .mist) }
        if entry.advanced { return ("✓ Đủ \(entry.needed) lần, lên mốc", .good) }
        return entry.correct
            ? ("✓ Đúng, \(entry.count)/\(entry.needed)", .good) : ("✕ Chưa đúng, 0/\(entry.needed)", .bad)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(note.0).font(.system(size: 14, weight: .semibold)).foregroundStyle(note.1)
                Spacer()
                Toggle(isOn: entry.quizMode, intent: ModeIntent(quiz: !entry.quizMode)) { Text("Kiểm tra trước") }
                    .toggleStyle(PillToggleStyle())
            }
            Text(card.text)
                .font(.title(34)).lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(.white).padding(.top, 6)
            if entry.asking {
                Text("nghĩa là gì?").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.gold)
                answers
            } else {
                details
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var answers: some View {
        VStack(spacing: 8) {
            ForEach(entry.four) { c in
                Button(intent: AnswerIntent(card: card.id, choice: c.id)) {
                    Text(c.text)
                        .font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.cream)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .background(Color.chip, in: .rect(cornerRadius: 16))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 8)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(card.ipa).font(.system(size: 17)).foregroundStyle(Color.mist).lineLimit(1).minimumScaleFactor(0.7)
            Text(card.vi).font(.system(size: 22, weight: .semibold)).foregroundStyle(Color.gold).padding(.top, 4)
            Text(card.en).padding(.top, 10)
            Text(highlighted(card, color: .gold)).padding(.top, 8)
            Text(card.exampleVi).font(.system(size: 15)).foregroundStyle(Color.mist).padding(.top, 2)
            Spacer(minLength: 6)
            if entry.answered {
                Button(intent: NextIntent()) {
                    Text("Tiếp")
                        .font(.system(size: 16, weight: .bold)).foregroundStyle(Color.ink)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background(Color.gold, in: .capsule)
                }
                .buttonStyle(.plain)
            }
        }
        .font(.system(size: 17)).foregroundStyle(.white)
        .minimumScaleFactor(0.85)
    }
}

/// Widget chữ nhật ở Màn hình khóa: năm dòng chữ, hoặc cụm và hai nút.
struct LockCard: View {
    let entry: Entry

    private var card: Card { entry.card }
    /// Cụm và nghĩa không vừa một dòng thì tách làm hai, định nghĩa còn một dòng.
    private var long: Bool { card.text.count + card.vi.count + entry.note.count > 25 }

    var body: some View {
        if entry.asking {
            question
        } else if entry.answered {
            Button(intent: NextIntent()) { lines }.buttonStyle(.plain)
        } else {
            lines
        }
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 4) {
            (Text(card.text).bold() + Text(" nghĩa là gì?"))
                .font(.system(size: 13)).lineLimit(1).minimumScaleFactor(0.65)
            HStack(spacing: 6) {
                ForEach(entry.two) { c in
                    Button(intent: AnswerIntent(card: card.id, choice: c.id)) {
                        Text(c.text)
                            .font(.system(size: 13, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.75)
                            .multilineTextAlignment(.center).padding(.horizontal, 3)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(.white.opacity(0.2), in: .rect(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(long ? card.text : "\(card.text) · \(card.vi)").lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Text(entry.note).layoutPriority(1)
            }
            .fontWeight(.bold)
            if long { Text(card.vi).fontWeight(.semibold).lineLimit(1) }
            Text(card.en).lineLimit(long ? 1 : 2).minimumScaleFactor(0.85)
            Text(card.example).lineLimit(2).minimumScaleFactor(0.85).opacity(0.85)
        }
        .font(.system(size: 11))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

/// Widget tròn ở Màn hình khóa: chỉ để đổi chế độ.
struct RoundSwitch: View {
    let quiz: Bool

    var body: some View {
        Toggle(isOn: quiz, intent: ModeIntent(quiz: !quiz)) { Text("Kiểm tra trước") }
            .toggleStyle(RoundToggleStyle())
    }
}

struct RoundToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 5) {
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule().strokeBorder(lineWidth: 1.5)
                Circle().frame(width: 12, height: 12).padding(4)
            }
            .frame(width: 36, height: 20)
            Text(configuration.isOn ? "Hỏi" : "Đủ").font(.system(size: 13, weight: .semibold))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white.opacity(0.16), in: .circle)
        .animation(.snappy, value: configuration.isOn)
    }
}
