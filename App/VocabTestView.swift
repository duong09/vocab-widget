import SwiftUI

struct TestWord: Decodable, Identifiable {
    let text: String
    let real: Bool
    var id: String { text }
}

struct TestWords: Decodable { let words: [TestWord] }

private struct Scored: Decodable {
    let ok: Bool
    let fakes: [String]
}

/// Đo vốn từ: mỗi từ chỉ trả lời biết hay không biết. Có từ không có thật để trừ phần đoán.
struct VocabTestView: View {
    enum Stage { case intro, asking, unsure, result }

    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State var stage = Stage.intro
    @State var at = 0
    @State private var words: [TestWord] = []
    @State private var yes: [String] = []
    @State private var fakes: [String] = []

    var body: some View {
        VStack(spacing: 20) {
            TopBar(title: "Đo vốn từ") { dismiss() }
            switch stage {
            case .intro: intro
            case .asking: asking
            case .unsure: unsure
            case .result: result
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.cream)
        .night()
        .onAppear { if words.isEmpty { load() } }
    }

    private func load() {
        let t: TestWords? = Core.call("vocab_words", ["salt": Int(Date().timeIntervalSince1970)])
        words = t?.words ?? []
    }

    private func start() {
        load()
        yes = []
        at = 0
        stage = .asking
    }

    private func answer(_ known: Bool) {
        guard at < words.count else { return }
        if known { yes.append(words[at].text) }
        if at + 1 < words.count {
            at += 1
            return
        }
        let r: Scored? = Core.call("vocab_score", ["asked": words.map(\.text), "yes": yes])
        fakes = r?.fakes ?? []
        model.reload()
        stage = r?.ok == true ? .result : .unsure
    }

    private func back() {
        guard at > 0 else { return }
        at -= 1
        yes.removeAll { $0 == words[at].text }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer(minLength: 0)
            Text("Bạn biết khoảng\nbao nhiêu từ?").font(.title(34)).foregroundStyle(Color.snow)
            VStack(alignment: .leading, spacing: 14) {
                line("rectangle.stack", "Bạn xem \(words.count) từ, mất khoảng 3 phút.")
                line("checkmark", "Chỉ chọn Biết khi bạn nói được nghĩa của từ.")
                line("questionmark", "Trong đó có vài từ không có thật. App dùng chúng để trừ phần đoán, nên bạn đừng đoán.")
                line("arrow.up.forward", "Sau đó app dạy bù các từ thông dụng bạn còn thiếu trước từ hiếm.")
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading).panel()
            Spacer(minLength: 0)
            Button("Bắt đầu") { start() }.buttonStyle(GoldButton())
        }
    }

    private func line(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.gold).frame(width: 24)
            Text(text).font(.system(size: 16)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var asking: some View {
        VStack(spacing: 20) {
            ProgressView(value: Double(at), total: Double(max(words.count, 1))).tint(.gold)
                .accessibilityLabel("Từ \(at + 1) trên \(words.count)")
            Spacer()
            if at < words.count {
                Text(words[at].text).font(.title(44)).foregroundStyle(Color.snow)
                    .lineLimit(1).minimumScaleFactor(0.5).id(at).transition(.opacity)
            }
            Text("Bạn có biết nghĩa của từ này không?").font(.system(size: 16)).foregroundStyle(Color.mist)
            Spacer()
            HStack(spacing: 12) {
                Button { answer(false) } label: { choice("Không biết", .chip, .cream) }
                Button { answer(true) } label: { choice("Biết", .glow, .ink) }
            }
            .buttonStyle(.plain)
            Button("Quay lại từ trước") { back() }
                .font(.system(size: 15, weight: .medium)).foregroundStyle(Color.mist).frame(minHeight: 44)
                .buttonStyle(.plain).opacity(at > 0 ? 1 : 0).disabled(at == 0)
        }
        .animation(.easeOut(duration: 0.15), value: at)
    }

    private func choice(_ text: String, _ back: Color, _ front: Color) -> some View {
        Text(text).font(.system(size: 18, weight: .bold)).foregroundStyle(front)
            .frame(maxWidth: .infinity).frame(height: 64)
            .background(back, in: .rect(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.edge, lineWidth: 1.5))
            .contentShape(.rect)
    }

    private var unsure: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()
            Text("Lần này chưa đo được").font(.title(32)).foregroundStyle(Color.snow)
            Text("Bạn đã chọn Biết cho \(fakes.count) từ không có thật, nên con số sẽ không đúng. Kết quả cũ, nếu có, vẫn được giữ.")
                .font(.system(size: 17)).fixedSize(horizontal: false, vertical: true)
            Text(fakes.joined(separator: ", ")).font(.system(size: 15)).foregroundStyle(Color.mist)
            Spacer()
            Button("Làm lại") { start() }.buttonStyle(GoldButton())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var result: some View {
        if let v = model.today.vocab {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Bạn biết khoảng").font(.system(size: 16)).foregroundStyle(Color.mist)
                        Text(v.text).font(.title(34)).foregroundStyle(Color.snow).fixedSize(horizontal: false, vertical: true)
                        Text("Đây là ước lượng trong \(VocabScore.number(v.top)) từ thông dụng nhất, tính theo dạng gốc của từ. Mỗi lần đo có thể lệch vài trăm từ.")
                            .font(.system(size: 14)).foregroundStyle(Color.mist).fixedSize(horizontal: false, vertical: true)
                        if let e = v.earlier {
                            Text("Lần đo trước: \(e).").font(.system(size: 14)).foregroundStyle(Color.mist)
                        }
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Bạn biết bao nhiêu ở từng nhóm").font(.system(size: 16, weight: .semibold))
                        ForEach(Array(v.bands.enumerated()), id: \.0) { i, b in
                            band(i == 0 ? 1 : v.bands[i - 1].to + 1, b)
                        }
                        Text("Nhóm trên cùng là các từ gặp nhiều nhất. Nhóm dưới 90% được tính là còn thiếu.")
                            .font(.system(size: 14)).foregroundStyle(Color.mist).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(20).panel()
                    Text(plan(v)).font(.system(size: 16)).fixedSize(horizontal: false, vertical: true)
                    if !fakes.isEmpty {
                        Text("Từ không có thật mà bạn đã chọn Biết: \(fakes.joined(separator: ", ")).")
                            .font(.system(size: 14)).foregroundStyle(Color.mist).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden).shadowRoom()
            Button("Xong") { dismiss() }.buttonStyle(GoldButton())
            Button("Đo lại") { start() }.font(.system(size: 15, weight: .medium)).foregroundStyle(Color.mist)
                .frame(minHeight: 44).buttonStyle(.plain)
        } else {
            intro
        }
    }

    private func plan(_ v: VocabScore) -> String {
        if v.gaps == 0 { return "Kho hiện chưa có cụm nào dạy từ thông dụng bạn còn thiếu, nên app dạy theo chủ đề bạn chọn." }
        let left = v.gaps - v.learned
        if left == 0 { return "Bạn đã học hết \(v.gaps) cụm bù từ thông dụng trong kho. App dạy tiếp theo chủ đề bạn chọn." }
        return "Khoảng một nửa số cụm mới mỗi ngày sẽ dạy từ thông dụng và từ học thuật bạn còn thiếu, nửa còn lại theo chủ đề bạn chọn. Kho đang có \(left) cụm bù chưa học."
    }

    private func band(_ from: Int, _ b: VocabScore.Band) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Từ \(VocabScore.number(from)) đến \(VocabScore.number(b.to))").font(.system(size: 14))
                Spacer()
                Text("\(b.known)%").font(.system(size: 14, weight: .semibold)).monospacedDigit()
            }
            GeometryReader { g in
                Capsule().fill(Color.track)
                Capsule().fill(Color.gold).frame(width: g.size.width * CGFloat(b.known) / 100)
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .combine)
    }
}
