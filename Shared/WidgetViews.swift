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
    /// Các cỡ chữ thử trước tiên với đủ mọi mục (tham số thứ hai là -1), dành cho mục chỉ hiện khi còn chỗ.
    var full: [CGFloat] = []
    @ViewBuilder let content: (CGFloat, Int) -> Content

    private struct Try: Hashable { let scale: CGFloat; let drop: Int }

    private var tries: [Try] {
        full.map { Try(scale: $0, drop: -1) }
            + scales.map { Try(scale: $0, drop: 0) }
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
    /// Khung ở Màn hình khóa. Bỏ công tắc hỏi để dành chỗ cho chữ, và luôn có nút Tiếp vì khung không tự đổi đều được.
    var board = false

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
        if board && entry.asking {
            boardQuestion
        } else if compact {
            GeometryReader { g in small(g.size.width) }
        } else {
            large
        }
    }

    private var showsNext: Bool { compact && (entry.answered || (board && !entry.asking)) }

    private static func wide(_ s: String, _ font: UIFont) -> CGFloat { (s as NSString).size(withAttributes: [.font: font]).width }

    /// Cỡ chữ lớn nhất để cả cụm nằm trên một dòng rộng hết khung. Trả về nil khi cỡ nhỏ nhất vẫn không đủ, lúc đó cụm mới xuống dòng.
    private func oneLine(_ text: String, _ width: CGFloat, from top: Int) -> CGFloat? {
        stride(from: top, through: 16, by: -1).map { CGFloat($0) }.first { size in
            let base = UIFont.systemFont(ofSize: size)
            let font = base.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? base
            return Self.wide(text, font) <= width - 4
        }
    }

    /// Nghĩa tiếng Việt đứng cạnh các nút nếu vừa một dòng, để dành chiều cao cho định nghĩa và câu ví dụ.
    private func besideButtons(_ room: CGFloat) -> CGFloat? {
        guard look.meaning, !entry.asking else { return nil }
        if look.ipa, Self.wide(slotText, .systemFont(ofSize: 11, weight: .semibold)) > room { return nil }
        let text = look.prefix(card, at: "meaning") + look.cased(card.vi)
        return [19, 18, 17, 16, 15, 14].first { Self.wide(text, .systemFont(ofSize: $0, weight: .semibold)) <= room - 4 }
    }

    private var slotText: String { [note.0, look.ipa ? card.ipa : ""].filter { !$0.isEmpty }.joined(separator: "  ") }

    /// Cỡ vừa và khung to ở Màn hình khóa. Cụm từ có riêng một hàng rộng hết khung, các nút nằm ở hàng dưới, bên phải phiên âm.
    private func small(_ width: CGFloat) -> some View {
        let title = entry.asking ? entry.question : look.phrase ? look.cased(card.text) : ""
        let size = oneLine(title, width, from: entry.asking ? 20 : board ? 24 : 26)
        // Trừ cả khoảng cách hai bên Spacer, nếu không nghĩa vừa khít sẽ bị cắt đuôi.
        let room = width - 8 - (board ? 0 : SwitchStyle.small.width + 8) - (showsNext ? 68 : 0)
        let beside = besideButtons(room)
        // Không đủ một dòng thì phiên âm xuống hẳn dòng dưới, không bị ngắt giữa chừng.
        let gap = Self.wide(slotText, .systemFont(ofSize: 11, weight: .semibold)) > room ? "\n" : "  "
        return VStack(alignment: .leading, spacing: 3) {
            if !title.isEmpty {
                Text(title).font(.title(size ?? 17)).foregroundStyle(Color.snow)
                    .lineLimit(size == nil ? 2 : 1).minimumScaleFactor(size == nil ? 0.8 : 0.9)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    if entry.asking {
                        ending
                    } else {
                        if !slotText.isEmpty {
                            (Text(note.0.isEmpty ? "" : note.0 + (look.ipa ? gap : "")).fontWeight(.semibold).foregroundColor(note.1)
                                + Text(look.ipa ? card.ipa : "").foregroundColor(.mist))
                                .font(.system(size: 14)).lineLimit(beside == nil ? 2 : 1).minimumScaleFactor(0.7)
                        }
                        if let beside { meaning(beside).lineLimit(1).minimumScaleFactor(0.8) }
                    }
                }
                Spacer(minLength: 0)
                if showsNext { next(height: 30).frame(width: 60) }
                if !board { toggle(SwitchStyle(size: SwitchStyle.small)) }
            }
            if entry.asking {
                answers
            } else {
                Fitted(scales: [1.3, 1.2, 1.1, 1, 0.95, 0.9, 0.85, 0.8, 0.75, 0.7, 0.65, 0.6], drops: 1, full: [1.3, 1.2, 1.1, 1, 0.95, 0.9, 0.85, 0.8, 0.75]) {
                    details($0, drop: $1, beside: beside != nil)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Câu hỏi trên khung to. Khung đã cao hết mức iOS cho, nên câu hỏi gộp vào một dòng khi vừa, phần còn lại dành cho đáp án.
    private var boardQuestion: some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                ForEach([22, 20, 18], id: \.self) { size in
                    HStack(alignment: .firstTextBaseline, spacing: 8) { ask(size); ending }
                }
                VStack(alignment: .leading, spacing: 0) { ask(20); ending }
            }
            answers
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func ask(_ size: CGFloat) -> some View {
        Text(entry.question).font(.title(size)).foregroundStyle(Color.snow).lineLimit(1).minimumScaleFactor(0.6)
    }

    private var ending: some View {
        Text(entry.ending).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.gold).lineLimit(1)
    }

    private func toggle(_ style: SwitchStyle) -> some View {
        Toggle(isOn: entry.quizMode, intent: ModeIntent(quiz: !entry.quizMode)) { Text("Kiểm tra trước") }.toggleStyle(style)
    }

    private func meaning(_ size: CGFloat) -> some View {
        Text(look.prefix(card, at: "meaning") + look.cased(card.vi)).font(.system(size: size, weight: .semibold)).foregroundStyle(Color.gold)
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(note.0).font(.system(size: 14, weight: .semibold)).foregroundStyle(note.1).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                toggle(SwitchStyle())
            }
            if entry.asking {
                Text(entry.question).font(.title(36)).lineLimit(2).minimumScaleFactor(0.6).foregroundStyle(Color.snow)
                Text(entry.ending).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.gold)
                answers
            } else {
                Fitted(scales: [1.6, 1.45, 1.3, 1.2, 1.1, 1, 0.9, 0.8, 0.72], drops: 2) { details($0, drop: $1) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if entry.answered { next(height: 44) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func next(height: CGFloat) -> some View {
        Button(intent: NextIntent()) {
            Text("Tiếp")
                .font(.system(size: compact ? 14 : 16, weight: .bold)).foregroundStyle(Color.ink)
                .frame(maxWidth: .infinity).frame(height: height)
                .background(Color.glow, in: .capsule)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var answers: some View {
        if compact {
            // Cả bốn đáp án cùng một cỡ chữ, lớn nhất mà không đáp án nào bị cắt.
            Fitted(scales: [16, 15, 14, 13, 12, 11, 10], drops: 0) { size, _ in
                Grid(horizontalSpacing: 8, verticalSpacing: 5) {
                    GridRow { ForEach(entry.four.prefix(2)) { answer($0, size) } }
                    GridRow { ForEach(entry.four.suffix(2)) { answer($0, size) } }
                }
            }
        } else {
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(entry.four) { c in GridRow { answer(c, 17) } }
            }
        }
    }

    private func answer(_ c: Choice, _ size: CGFloat) -> some View {
        Button(intent: AnswerIntent(card: card.id, choice: c.id)) {
            Text(c.text)
                .font(.system(size: size, weight: .semibold)).foregroundStyle(Color.cream)
                .lineLimit(compact ? nil : 2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                // Hai hàng chia đều chiều cao, nên phải giữ chỗ cho đáp án nhiều dòng để nó không bị cắt thành "…".
                .fixedSize(horizontal: false, vertical: board)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.horizontal, compact ? 9 : 16)
                .background(Color.chip, in: .rect(cornerRadius: compact ? 13 : 16))
        }
        .buttonStyle(.plain)
    }

    /// `drop` -1 là đủ mọi mục, 0 là cỡ vừa bỏ câu dịch, 1 là bỏ câu ví dụ, 2 là bỏ thêm phiên âm. `beside` là nghĩa đã nằm cạnh các nút. Chỉ dùng khi chữ đã nhỏ hết mức mà vẫn không đủ chỗ.
    private func details(_ k: CGFloat, drop: Int, beside: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: (compact ? 2 : 6) * k) {
            if look.phrase && !compact { Text(look.cased(card.text)).font(.title(32 * k)).foregroundStyle(Color.snow) }
            if look.ipa && !compact && drop < 2 { Text(card.ipa).font(.system(size: 16 * k)).foregroundStyle(Color.mist) }
            if look.meaning && !beside { meaning(21 * k) }
            if look.definition { Text(look.prefix(card, at: "definition") + card.en).font(.system(size: 16 * k)).foregroundStyle(Color.snow) }
            if look.example && drop < 1 {
                Text(highlighted(card, color: .gold)).font(.system(size: 16 * k)).foregroundStyle(Color.snow)
                if !compact || drop < 0 { Text(card.exampleVi).font(.system(size: (compact ? 15 : 14) * k)).foregroundStyle(Color.mist) }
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
