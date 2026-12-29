import SwiftUI

/// Góp ý sau khi chấm: âm cần sửa ở trên, nhấn nhá ở dưới. Phần nào không có gì để nói thì không hiện.
struct Advice: View {
    let score: Pronunciation
    /// Tên thẻ và dòng nhỏ của phần sửa âm khi chưa đạt.
    let title, note: String
    let hear: (String) -> Void

    private var fixes: [Pronunciation.Fix] { score.fixes ?? [] }

    var body: some View {
        VStack(spacing: 14) {
            if !score.ok || !fixes.isEmpty { sounds }
            if let m = score.melody, !m.tips.isEmpty { MelodyCard(melody: m, passed: score.ok) }
        }
    }

    private var sounds: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Moon(happy: score.ok, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(score.ok ? "Đạt rồi, còn \(fixes.count) âm nên sửa" : title).font(.system(size: 17, weight: .bold))
                    Text(score.ok ? "Sửa thêm chỗ này là hay hơn nhiều" : note).font(.system(size: 14)).foregroundStyle(Color.mist)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            FixRows(list: fixes, hear: hear)
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading).glass(dense: true)
    }
}

/// Những chỗ cần sửa, mỗi hàng một âm: bạn đã đọc thành gì và sửa thế nào. Bấm vào thì nghe từ đó.
struct FixRows: View {
    let list: [Pronunciation.Fix]
    let hear: (String) -> Void

    var body: some View {
        ForEach(list, id: \.self) { f in
            Divider().overlay(Color.line.opacity(0.6))
            Button { hear(f.word) } label: {
                HStack(spacing: 12) {
                    Text("/\(f.ipa)/").font(.system(size: 18, weight: .bold)).foregroundStyle(f.score < 60 ? Color.bad : .gold)
                        .frame(width: 56, height: 44).background(Color.chip, in: .rect(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.word).font(.system(size: 16, weight: .semibold))
                        advice(f).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "speaker.wave.2.fill").foregroundStyle(Color.gold)
                }
                .multilineTextAlignment(.leading).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint("Nghe từ này")
        }
    }

    private func advice(_ f: Pronunciation.Fix) -> Text {
        let tip = Text(f.tip).foregroundStyle(Color.mist)
        guard let said = f.said else { return tip }
        return Text(said + " ").fontWeight(.bold).foregroundStyle(Color.cream) + tip
    }
}

/// Đường lên xuống của giọng người học cạnh giọng mẫu, kèm một hai việc nên sửa.
struct MelodyCard: View {
    let melody: Pronunciation.Melody
    let passed: Bool

    /// Cụm ngắn thì chỉ có trọng âm của từ để nói.
    private var short: Bool { melody.beats.count <= 6 && melody.tips.first?.kind == "stress" }
    private var title: String { short ? "Nhấn sai âm tiết" : passed ? "Đạt rồi, nói tự nhiên hơn nhé" : "Nhấn nhá cho tự nhiên" }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "waveform").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.gold)
                    .frame(width: 44, height: 44).background(Color.chip, in: .circle).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 17, weight: .bold))
                    Text(melody.note).font(.system(size: 14)).foregroundStyle(Color.mist)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 6) { ForEach(Array(melody.rows.enumerated()), id: \.offset) { BeatRow(beats: $0.element) } }
                .accessibilityElement(children: .ignore).accessibilityLabel(spoken)
            legend
            ForEach(melody.tips, id: \.self) { t in
                Divider().overlay(Color.line.opacity(0.6))
                HStack(spacing: 12) {
                    Image(systemName: icon(t.kind)).font(.system(size: 18, weight: .bold)).foregroundStyle(Color.gold)
                        .frame(width: 56, height: 44).background(Color.chip, in: .rect(cornerRadius: 14)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.title).font(.system(size: 16, weight: .semibold))
                        Text(t.text).font(.system(size: 14)).foregroundStyle(Color.mist)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading).glass(dense: true)
    }

    private var legend: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                HStack(spacing: 3) { ForEach(0..<4, id: \.self) { _ in Circle().fill(Color.gold).frame(width: 3, height: 3) } }
                Text("Giọng mẫu")
            }
            HStack(spacing: 6) {
                Capsule().fill(Color.snow).frame(width: 20, height: 3)
                Text("Bạn")
            }
            if melody.beats.contains(where: \.off) {
                HStack(spacing: 6) {
                    Circle().fill(Color.bad).frame(width: 9, height: 9)
                    Text("Chỗ cần sửa")
                }
            }
        }
        .font(.system(size: 13)).foregroundStyle(Color.mist).lineLimit(1).minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity).accessibilityHidden(true)
    }

    private var spoken: String {
        "Những chỗ cần nhấn: " + melody.beats.filter(\.strong).map(\.text).joined(separator: ", ")
    }

    private func icon(_ kind: String) -> String {
        switch kind {
        case "light": "leaf.fill"
        case "ending": "arrow.down.right"
        case "flat": "waveform.path"
        case "join": "link"
        default: "arrow.up"
        }
    }
}

extension Pronunciation.Melody {
    /// Câu dài thì chia nhiều hàng gần bằng nhau, không cắt giữa từ.
    fileprivate var rows: [[Beat]] {
        let most: CGFloat = 290
        let whole = beats.reduce(0) { $0 + $1.room }
        let count = Int((whole / most).rounded(.up))
        // Bắt đầu từ mức chia đều rồi nới dần tới khi đủ ít hàng.
        for limit in stride(from: whole / CGFloat(max(count, 1)), to: most, by: 8) {
            let split = rows(within: limit)
            if split.count <= count { return split }
        }
        return rows(within: most)
    }

    private func rows(within limit: CGFloat) -> [[Beat]] {
        var out: [[Beat]] = [[]]
        var used: CGFloat = 0
        for word in Dictionary(grouping: beats, by: \.word).sorted(by: { $0.key < $1.key }).map(\.value) {
            let room = word.reduce(0) { $0 + $1.room }
            if used > 0, used + room > limit {
                out.append([])
                used = 0
            }
            out[out.count - 1] += word
            used += room
        }
        return out
    }
}

private extension Pronunciation.Melody.Beat {
    /// Bề ngang ước chừng của chữ, để chữ dài được chỗ rộng hơn.
    var room: CGFloat { CGFloat(text.count) * 8 + 9 }
}

/// Một hàng âm tiết: hai đường giọng, chấm to ở chỗ phải nhấn, rồi tới chữ.
private struct BeatRow: View {
    let beats: [Pronunciation.Melody.Beat]
    private let height: CGFloat = 52

    var body: some View {
        GeometryReader { g in
            let columns = split(g.size.width)
            ZStack(alignment: .topLeading) {
                Curve(points: points(columns, \.sample)).stroke(Color.gold, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [0.1, 6]))
                Curve(points: points(columns, \.you)).stroke(Color.snow, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                ForEach(Array(beats.enumerated()), id: \.offset) { i, b in
                    let x = columns[i].middle
                    Circle().fill(b.off ? Color.bad : .snow).frame(width: b.off ? 13 : 8, height: b.off ? 13 : 8)
                        .overlay(Circle().strokeBorder(b.off ? Color.snow : .clear, lineWidth: 1.5))
                        .position(x: x, y: level(b.you))
                    Circle().fill(b.strong ? Color.glow : .mist).frame(width: b.strong ? 15 : 6, height: b.strong ? 15 : 6)
                        .position(x: x, y: height + 26)
                    Text(b.text).font(.system(size: 14, weight: b.strong ? .bold : .regular)).underline(b.off)
                        .foregroundStyle(b.off ? Color.bad : b.strong ? .snow : .mist)
                        .lineLimit(1).minimumScaleFactor(0.7).frame(width: columns[i].width)
                        .position(x: x, y: height + 47)
                }
            }
        }
        .frame(height: height + 58)
    }

    private func split(_ width: CGFloat) -> [(middle: CGFloat, width: CGFloat)] {
        let whole = beats.reduce(0) { $0 + $1.room }
        var left: CGFloat = 0
        return beats.map { b in
            let w = b.room / max(whole, 1) * width
            defer { left += w }
            return (left + w / 2, w)
        }
    }

    /// 100 là chỗ cao nhất của cả hai giọng.
    private func level(_ n: Int) -> CGFloat { 9 + (height - 9) * (1 - CGFloat(n) / 100) }

    private func points(_ columns: [(middle: CGFloat, width: CGFloat)], _ value: KeyPath<Pronunciation.Melody.Beat, Int>) -> [CGPoint] {
        zip(beats, columns).map { CGPoint(x: $1.middle, y: level($0[keyPath: value])) }
    }
}

/// Đường cong mềm đi qua mọi điểm.
private struct Curve: Shape {
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for (a, b) in zip(points, points.dropFirst()) {
            let middle = (a.x + b.x) / 2
            path.addCurve(to: b, control1: CGPoint(x: middle, y: a.y), control2: CGPoint(x: middle, y: b.y))
        }
        return path
    }
}
