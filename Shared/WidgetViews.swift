import AppIntents
import SwiftUI
import UIKit

/// Câu ví dụ có cụm được tô đậm, nếu cụm xuất hiện nguyên dạng.
func highlighted(_ card: Card, color: Color) -> AttributedString {
    var s = AttributedString(card.example)
    if let r = s.range(of: card.text, options: .caseInsensitive) {
        s[r].foregroundColor = color
        s[r].inlinePresentationIntent = .stronglyEmphasized
    }
    return s
}

/// Thử từng cỡ chữ từ lớn xuống nhỏ, lấy cỡ đầu tiên vừa khung. Chữ xuống dòng chứ không bị cắt.
/// Cỡ nhỏ nhất vẫn không vừa thì bỏ bớt mục (tham số thứ hai) thay vì để chữ tràn ra ngoài.
struct Fitted<Content: View>: View {
    let scales: [CGFloat]
    let drops: Int
    @ViewBuilder let content: (CGFloat, Int) -> Content

    private struct Try: Hashable { let scale: CGFloat; let drop: Int }

    private var tries: [Try] {
        scales.map { Try(scale: $0, drop: 0) }
            + (0..<drops).flatMap { d in scales.suffix(3).map { Try(scale: $0, drop: d + 1) } }
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach(tries, id: \.self) { content($0.scale, $0.drop) }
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
            ? ("✓ Đúng, \(entry.count)/\(entry.needed)", .good) : ("✕ Chưa đúng, \(entry.count)/\(entry.needed)", .bad)
    }

    var body: some View {
        if compact {
            GeometryReader { g in board(titled: titleSize(g.size.width)) }
        } else {
            board(titled: nil)
        }
    }

    private var titleInBar: Bool { compact && look.phrase && !entry.asking }

    private var showsNext: Bool { compact && (entry.answered || (always && !entry.asking)) }

    /// Cỡ chữ để cụm nằm cạnh các nút ở hàng đầu, nhường chỗ bên dưới cho phiên âm và định nghĩa.
    /// Không vừa một dòng thì trả về nil, cụm xuống hai dòng ngay ở hàng đầu.
    private func titleSize(_ width: CGFloat) -> CGFloat? {
        guard titleInBar else { return nil }
        let room = width - SwitchStyle.width - 8 - (showsNext ? 72 : 0) - 4
        let text = look.cased(card.text)
        func wide(_ s: String, _ size: CGFloat) -> CGFloat {
            let base = UIFont.systemFont(ofSize: size)
            let font = base.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? base
            return (s as NSString).size(withAttributes: [.font: font]).width
        }
        return (note.0.isEmpty ? [30, 28, 26, 24, 22, 20] : [22, 20, 18]).first { wide(text, $0) <= room }
    }

    private func board(titled: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 8) {
            HStack(spacing: 8) {
                if titleInBar {
                    VStack(alignment: .leading, spacing: 0) {
                        if !note.0.isEmpty { Text(note.0).font(.system(size: 12, weight: .semibold)).foregroundStyle(note.1).lineLimit(1) }
                        if let titled {
                            Text(look.cased(card.text)).font(.title(titled)).foregroundStyle(.white).fixedSize()
                        } else {
                            Text(look.cased(card.text)).font(.title(18)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.7)
                        }
                    }
                } else if entry.asking && compact {
                    (Text(entry.question).font(.title(20)).foregroundColor(.white) + Text("  \(entry.ending)").font(.system(size: 14, weight: .semibold)).foregroundColor(.gold))
                        .lineLimit(2).minimumScaleFactor(0.6)
                } else {
                    Text(note.0).font(.system(size: 14, weight: .semibold)).foregroundStyle(note.1).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                if showsNext { next(height: 32).frame(width: 64) }
                Toggle(isOn: entry.quizMode, intent: ModeIntent(quiz: !entry.quizMode)) { Text("Kiểm tra trước") }
                    .toggleStyle(SwitchStyle())
            }
            if entry.asking {
                if !compact {
                    Text(entry.question).font(.title(36)).lineLimit(2).minimumScaleFactor(0.6).foregroundStyle(.white)
                    Text(entry.ending).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.gold)
                }
                answers
            } else {
                Fitted(scales: compact ? [1.3, 1.2, 1.1, 1, 0.95, 0.9, 0.85, 0.8, 0.75, 0.7, 0.65] : [1.6, 1.45, 1.3, 1.2, 1.1, 1, 0.9, 0.8, 0.72], drops: 2) {
                    details($0, drop: $1, phrase: !titleInBar)
                }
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
                .lineLimit(compact ? 3 : 2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.horizontal, compact ? 12 : 16)
                .background(Color.chip, in: .rect(cornerRadius: compact ? 13 : 16))
        }
        .buttonStyle(.plain)
    }

    /// `drop` 1 là bỏ câu ví dụ, 2 là bỏ thêm phiên âm. Chỉ dùng khi chữ đã nhỏ hết mức mà vẫn không đủ chỗ.
    private func details(_ k: CGFloat, drop: Int, phrase: Bool) -> some View {
        VStack(alignment: .leading, spacing: (compact ? 2 : 6) * k) {
            if look.phrase && phrase { Text(look.cased(card.text)).font(.title((compact ? 26 : 32) * k)).foregroundStyle(.white) }
            if look.ipa && drop < 2 { Text(card.ipa).font(.system(size: 16 * k)).foregroundStyle(Color.mist) }
            if look.meaning {
                Text(look.prefix(card, at: "meaning") + look.cased(card.vi)).font(.system(size: 21 * k, weight: .semibold)).foregroundStyle(Color.gold)
            }
            if look.definition { Text(look.prefix(card, at: "definition") + card.en).font(.system(size: 16 * k)).foregroundStyle(.white) }
            if look.example && drop < 1 {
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
        VStack(alignment: .leading, spacing: 2) {
            // Cụm dài thì bỏ phần đuôi câu hỏi để dành chiều cao cho đáp án.
            ViewThatFits(in: .horizontal) {
                (Text(entry.question).bold() + Text(" \(entry.ending)")).font(.system(size: 14)).fixedSize()
                Text(entry.question).bold().font(.system(size: 14)).lineLimit(1).minimumScaleFactor(0.6)
            }
            // Xếp dọc, mỗi đáp án rộng hết khung, để định nghĩa dài nhất vẫn đủ chỗ trong hai dòng.
            VStack(spacing: 3) {
                ForEach(entry.two) { c in
                    Button(intent: AnswerIntent(card: card.id, choice: c.id)) {
                        Text(c.text)
                            .font(.system(size: 13, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.65)
                            .multilineTextAlignment(.center).padding(.horizontal, 6)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(.white.opacity(0.2), in: .rect(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var lines: some View {
        Fitted(scales: [20, 18, 16, 15, 14, 13, 12, 11, 10], drops: 2) { size, drop in
            VStack(alignment: .leading, spacing: 0) {
                Text(heading).fontWeight(.bold)
                if look.ipa && drop < 2 { Text(card.ipa) }
                if look.definition { Text(look.prefix(card, at: "definition") + card.en) }
                if look.example && drop < 1 { Text(card.example).opacity(0.85) }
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
        // Màn hình khóa chỉ có một màu, nên bật thì tô đặc, tắt thì chỉ có viền.
        ZStack(alignment: configuration.isOn ? .trailing : .leading) {
            if configuration.isOn { Capsule().opacity(0.45) }
            Capsule().strokeBorder(lineWidth: 1.5)
            Circle().frame(width: 18, height: 18).padding(4)
        }
        .frame(width: 46, height: 26)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white.opacity(0.16), in: .circle)
        .animation(.snappy, value: configuration.isOn)
    }
}
