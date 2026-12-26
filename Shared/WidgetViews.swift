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

/// Thử từng cỡ chữ từ lớn xuống nhỏ, lấy cỡ đầu tiên vừa khung.
struct Fitted<Content: View>: View {
    let scales: [CGFloat]
    @ViewBuilder let content: (CGFloat) -> Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach(scales, id: \.self) { content($0) }
        }
    }
}

/// Widget ở Màn hình chính. `compact` là cỡ vừa, còn lại là cỡ lớn. Cả hai rộng hết cỡ iOS cho phép.
struct HomeCard: View {
    let entry: Entry
    var compact = false
    /// Khung ở Màn hình khóa không tự đổi đều được, nên luôn có nút Tiếp.
    var always = false

    private var card: Card { entry.card }
    private var look: Look { entry.home }

    private var note: (String, Color) {
        if entry.asking { return ("Câu hỏi", .mist) }
        guard entry.answered else { return (look.kind && look.kind_at == "phrase" ? card.kind : "", .mist) }
        if entry.advanced { return (compact ? "✓ Lên mốc" : "✓ Đủ \(entry.needed) lần, lên mốc", .good) }
        return entry.correct
            ? ("✓ Đúng, \(entry.count)/\(entry.needed)", .good) : ("✕ Chưa đúng, 0/\(entry.needed)", .bad)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 8) {
            HStack(spacing: 8) {
                if entry.asking && compact {
                    (Text(card.text).font(.title(20)).foregroundColor(.white) + Text("  nghĩa là gì?").font(.system(size: 14, weight: .semibold)).foregroundColor(.gold))
                        .lineLimit(1).minimumScaleFactor(0.55)
                } else {
                    Text(note.0).font(.system(size: 14, weight: .semibold)).foregroundStyle(note.1).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                if compact && (entry.answered || (always && !entry.asking)) { next(height: 32).frame(width: 64) }
                Toggle(isOn: entry.quizMode, intent: ModeIntent(quiz: !entry.quizMode)) { Text("Kiểm tra trước") }
                    .toggleStyle(PillToggleStyle())
            }
            if entry.asking {
                if !compact {
                    Text(card.text).font(.title(36)).lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(.white)
                    Text("nghĩa là gì?").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.gold)
                }
                answers
            } else {
                Fitted(scales: compact ? [1.3, 1.15, 1, 0.9, 0.8, 0.72, 0.65, 0.58] : [1.6, 1.45, 1.3, 1.2, 1.1, 1, 0.9, 0.8]) { details($0) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: compact ? .leading : .topLeading)
                if entry.answered && !compact { next(height: 44) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func next(height: CGFloat) -> some View {
        Button(intent: NextIntent()) {
            Text("Tiếp")
                .font(.system(size: compact ? 14 : 16, weight: .bold)).foregroundStyle(Color.ink)
                .frame(maxWidth: .infinity).frame(height: height)
                .background(Color.gold, in: .capsule)
        }
        .buttonStyle(.plain)
    }

    private var answers: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: compact ? 6 : 8) {
            if compact {
                GridRow { ForEach(entry.four.prefix(2)) { answer($0) } }
                GridRow { ForEach(entry.four.suffix(2)) { answer($0) } }
            } else {
                ForEach(entry.four) { c in GridRow { answer(c) } }
            }
        }
    }

    private func answer(_ c: Choice) -> some View {
        Button(intent: AnswerIntent(card: card.id, choice: c.id)) {
            Text(c.text)
                .font(.system(size: compact ? 15 : 17, weight: .semibold)).foregroundStyle(Color.cream)
                .lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.horizontal, compact ? 12 : 16)
                .background(Color.chip, in: .rect(cornerRadius: compact ? 13 : 16))
        }
        .buttonStyle(.plain)
    }

    private func details(_ k: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: (compact ? 2 : 6) * k) {
            if look.phrase { Text(look.cased(card.text)).font(.title(32 * k)).foregroundStyle(.white) }
            if look.ipa { Text(card.ipa).font(.system(size: 16 * k)).foregroundStyle(Color.mist) }
            if look.meaning {
                Text(look.prefix(card, at: "meaning") + look.cased(card.vi)).font(.system(size: 21 * k, weight: .semibold)).foregroundStyle(Color.gold)
            }
            if look.definition { Text(look.prefix(card, at: "definition") + card.en).font(.system(size: 16 * k)).foregroundStyle(.white) }
            if look.example {
                Text(highlighted(card, color: .gold)).font(.system(size: 16 * k)).foregroundStyle(.white)
                if !compact { Text(card.exampleVi).font(.system(size: 14 * k)).foregroundStyle(Color.mist) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Widget chữ nhật ở Màn hình khóa. iOS cố định khung này, nên chữ tự lớn hết mức còn vừa.
struct LockCard: View {
    let entry: Entry

    private var card: Card { entry.card }
    private var look: Look { entry.lock }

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
                .font(.system(size: 14)).lineLimit(1).minimumScaleFactor(0.55)
            HStack(spacing: 6) {
                ForEach(entry.two) { c in
                    Button(intent: AnswerIntent(card: card.id, choice: c.id)) {
                        Text(c.text)
                            .font(.system(size: 14, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.7)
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
        Fitted(scales: [20, 18, 16, 15, 14, 13, 12, 11, 10, 9]) { size in
            VStack(alignment: .leading, spacing: 0) {
                Text(heading).fontWeight(.bold)
                if look.ipa { Text(card.ipa) }
                if look.definition { Text(look.prefix(card, at: "definition") + card.en) }
                if look.example { Text(card.example).opacity(0.85) }
            }
            .font(.system(size: size))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    private var heading: String {
        var parts: [String] = []
        if entry.answered { parts.append(entry.note) }
        if look.phrase { parts.append(look.prefix(card, at: "phrase") + look.cased(card.text)) }
        if look.meaning { parts.append(look.prefix(card, at: "meaning") + look.cased(card.vi)) }
        return parts.joined(separator: " · ")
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
