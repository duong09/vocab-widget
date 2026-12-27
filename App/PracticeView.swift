import SwiftUI

struct Level: Decodable, Identifiable {
    let n: Int
    let level: String
    let done, open: Bool
    var id: Int { n }
}

/// Bản đồ cấp: các vì sao nối thành chòm sao, cấp 1 ở dưới cùng.
struct PracticeView: View {
    @EnvironmentObject private var model: Model
    @State private var levels: [Level] = []
    @State private var picked = 1
    @State private var playing: Playing?
    /// Đang xem phần luyện đề Reading.
    @State var exams = false

    private struct Playing: Identifiable { let id: Int }
    private struct Reply: Decodable { let levels: [Level] }

    private let step: CGFloat = 116
    private var current: Int { levels.last(where: \.open)?.n ?? 1 }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Luyện tập").font(.title(34)).foregroundStyle(.white)
                Spacer()
                Text(exams ? "Reading" : "\(levels.filter(\.done).count) trên \(levels.count) cấp").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.mist)
            }
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 8)
            Segments(names: ["Từ vựng", "Luyện đề"], at: Binding { exams ? 1 : 0 } set: { exams = $0 == 1 }).padding(.horizontal, 20).padding(.bottom, 8)
            if exams { ExamList() } else { map }
        }
        .foregroundStyle(Color.cream)
        .night()
        .onAppear(perform: load)
        .onReceive(model.$today) { _ in load() }
        .fullScreenCover(item: $playing, onDismiss: load) { QuizView(level: $0.id, last: levels.count) }
    }

    private var map: some View {
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(levels.reversed()) { l in
                            node(l).frame(maxWidth: .infinity).frame(height: step).background { link(l) }.id(l.n)
                        }
                    }
                    .padding(.vertical, 12)
                }
                .scrollIndicators(.hidden)
                .onAppear {
                    load()
                    // Đợi bản đồ dựng xong rồi mới cuộn tới cấp đang mở.
                    Task { reader.scrollTo(current, anchor: current <= 3 ? .bottom : .center) }
                }
            }
            Button(levels.first { $0.n == picked }?.done == true ? "Làm lại cấp \(picked)" : "Bắt đầu cấp \(picked)") { playing = Playing(id: picked) }
                .buttonStyle(GoldButton()).disabled(levels.isEmpty).padding(20)
        }
    }

    private func load() {
        let before = levels.isEmpty ? 0 : current
        let r: Reply? = Core.call("levels")
        levels = r?.levels ?? []
        if current != before { picked = current }
    }

    /// Vị trí ngang của mỗi cấp, uốn qua lại.
    private func side(_ n: Int) -> CGFloat { [0.2, 0.5, 0.8, 0.5][(n - 1) % 4] }

    private func node(_ l: Level) -> some View {
        let on = l.n == picked
        let size: CGFloat = on ? 68 : 54
        return GeometryReader { g in
            Button { picked = l.n } label: {
                VStack(spacing: 6) {
                    ZStack {
                        Circle().fill(l.done ? Color.gold : on ? Color.chip : Color(hex: 0x13294A))
                        Circle().strokeBorder(l.open ? Color(hex: 0xFFE3A3) : Color(hex: 0x46638D), lineWidth: on ? 3 : 2)
                        Image(systemName: l.done ? "checkmark" : l.open ? "star.fill" : "lock.fill")
                            .font(.system(size: on ? 26 : 20, weight: .bold))
                            .foregroundStyle(l.done ? Color.ink : l.open ? Color.gold : Color(hex: 0x7F90AC))
                    }
                    .frame(width: size, height: size)
                    .shadow(color: on ? Color.gold.opacity(0.7) : .clear, radius: 18)
                    Text("Cấp \(l.n) · \(l.level)").font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(l.open ? Color.cream : Color(hex: 0x9FB0C8))
                }
                .frame(width: 110, height: step).contentShape(.rect)
            }
            .buttonStyle(.plain).disabled(!l.open)
            .accessibilityLabel("Cấp \(l.n), trình độ \(l.level), \(l.done ? "đã qua" : l.open ? "đang mở" : "chưa mở")")
            .accessibilityAddTraits(on ? .isSelected : [])
            .position(x: g.size.width * side(l.n), y: step / 2)
        }
    }

    /// Nét nối từ một cấp lên cấp kế tiếp. Vẽ riêng từng nét để bản đồ dài bao nhiêu cũng được.
    @ViewBuilder private func link(_ l: Level) -> some View {
        if l.n < levels.count {
            GeometryReader { g in
                // Tâm ngôi sao nằm cao hơn giữa hàng vì bên dưới có tên cấp.
                let a = CGPoint(x: g.size.width * side(l.n), y: step / 2 - 12)
                let b = CGPoint(x: g.size.width * side(l.n + 1), y: -step / 2 - 12)
                let d = hypot(b.x - a.x, b.y - a.y)
                let u = CGPoint(x: (b.x - a.x) / d, y: (b.y - a.y) / d)
                Path { p in
                    p.move(to: CGPoint(x: a.x + u.x * 42, y: a.y + u.y * 42))
                    p.addLine(to: CGPoint(x: b.x - u.x * 56, y: b.y - u.y * 56))
                }
                .stroke(l.done ? Color.gold : Color(hex: 0x5A749C), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: l.done ? [] : [3, 7]))
            }
            .accessibilityHidden(true)
        }
    }
}

/// Vầng trăng nhỏ của app: cười khi đúng, động viên khi sai.
struct Moon: View {
    var happy = true
    var size: CGFloat = 56

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(hex: 0xFFE3A3), .gold], startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().fill(Color(hex: 0xE19537).opacity(0.35)).frame(width: size * 0.16).offset(x: size * 0.28, y: -size * 0.24)
            Circle().fill(Color(hex: 0xE19537).opacity(0.35)).frame(width: size * 0.1).offset(x: -size * 0.32, y: size * 0.2)
            HStack(spacing: size * 0.2) { eye; eye }.offset(y: -size * 0.06)
            Mouth(up: happy).stroke(Color.ink, style: StrokeStyle(lineWidth: size * 0.05, lineCap: .round))
                .frame(width: size * 0.26, height: size * 0.1).offset(y: size * 0.16)
        }
        .frame(width: size, height: size)
        .shadow(color: .gold.opacity(happy ? 0.7 : 0.25), radius: size * 0.25)
        .accessibilityHidden(true)
    }

    private var eye: some View { Capsule().fill(Color.ink).frame(width: size * 0.08, height: size * (happy ? 0.13 : 0.08)) }

    private struct Mouth: Shape {
        let up: Bool
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.minX, y: up ? r.minY : r.midY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: up ? r.minY : r.midY), control: CGPoint(x: r.midX, y: up ? r.maxY * 2 : r.minY - r.height * 0.4))
            return p
        }
    }
}

/// Khung bao cụm được hỏi và các đáp án.
struct QuizFrame: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 18).padding(.vertical, 20)
            .background(Color(hex: 0x0B2542).opacity(0.62), in: .rect(cornerRadius: 30))
            .overlay(RoundedRectangle(cornerRadius: 30).strokeBorder(.white.opacity(0.16), lineWidth: 1))
    }
}

/// Bầu trời dày sao của bài kiểm tra, vẽ bằng số giả ngẫu nhiên nên lần nào cũng như nhau.
struct StarField: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x030814), Color(hex: 0x04122A), Color(hex: 0x071F40)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(hex: 0x123C70).opacity(0.55), .clear], center: UnitPoint(x: 0.25, y: 0.8), startRadius: 0, endRadius: 320)
            RadialGradient(colors: [Color(hex: 0x2A2C6B).opacity(0.35), .clear], center: UnitPoint(x: 0.8, y: 0.25), startRadius: 0, endRadius: 260)
            Canvas { ctx, size in
                var seed: UInt64 = 20_261_226
                func random() -> CGFloat {
                    seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                    return CGFloat(seed >> 40) / CGFloat(1 << 24)
                }
                for i in 0..<1100 {
                    let x = random() * size.width, y = random() * size.height
                    let bright = random()
                    let d: CGFloat = bright > 0.985 ? 2.2 : bright > 0.9 ? 1.4 : 0.8
                    let tint = i % 5 == 0 ? Color(hex: 0xAFC4FF) : i % 11 == 0 ? Color(hex: 0xFFE2BF) : .white
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)), with: .color(tint.opacity(0.15 + 0.65 * bright * bright)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct QuizItem: Decodable {
    let form, title, prompt, hint, say, answer, why: String
    let options, pairs: [Choice]
    let phrases: [String]
}

/// Bài kiểm tra một cấp: 10 câu trộn năm dạng, đúng từ 8 câu thì mở cấp sau.
struct QuizView: View {
    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State private var level: Int
    @State private var items: [QuizItem]
    @State private var need: Int
    @State private var at: Int
    @State private var picked: String?
    @State private var checked = false
    @State private var results: [Bool]
    @State private var finished = false
    @State private var passed = false
    @State private var leaving = false
    /// Câu ghép cặp: mục đang chọn bên trái, các cặp đã xong, cặp vừa ghép sai.
    @State private var left: String?
    @State private var matched: Set<String> = []
    @State private var clash: [String] = []
    @State private var missed = false
    private let last: Int

    private struct Quiz: Decodable { let questions: [QuizItem]; let need: Int? }
    private struct End: Decodable { let passed: Bool }

    /// `at`, `shown`, `results` chỉ dùng khi chụp ảnh kiểm tra.
    init(level: Int, last: Int = 30, at: Int = 0, shown: Bool? = nil, results: [Bool] = []) {
        self.last = last
        let quiz = Self.load(level)
        let items = quiz?.questions ?? []
        _level = State(initialValue: level)
        _items = State(initialValue: items)
        _need = State(initialValue: quiz?.need ?? 8)
        _at = State(initialValue: at)
        _results = State(initialValue: results)
        _finished = State(initialValue: !results.isEmpty)
        _passed = State(initialValue: results.filter { $0 }.count >= 8)
        if let shown, at < items.count {
            let q = items[at]
            _picked = State(initialValue: shown ? q.answer : q.options.first { $0.id != q.answer }?.id)
            _checked = State(initialValue: true)
        }
    }

    private static func load(_ level: Int) -> Quiz? { Core.call("quiz", ["n": level, "salt": Int.random(in: 0..<1_000_000)]) }

    private var item: QuizItem? { at < items.count ? items[at] : nil }
    private var right: Int { results.filter { $0 }.count }

    var body: some View {
        VStack(spacing: 16) {
            if finished {
                ending
            } else if let item {
                HStack(spacing: 12) {
                    Button { results.isEmpty ? dismiss() : (leaving = true) } label: {
                        Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.mist)
                            .frame(width: 44, height: 44).background(.white.opacity(0.1), in: .circle)
                            .overlay(Circle().strokeBorder(.white.opacity(0.16), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Thoát")
                    bar(Double(at + (checked || matched.count == 4 ? 1 : 0)) / Double(max(items.count, 1)))
                        .accessibilityLabel("Câu \(at + 1) trên \(items.count)")
                }
                .padding(.horizontal, 8)
                Text(item.title).font(.system(size: 21, weight: .bold)).foregroundStyle(Color.gold).multilineTextAlignment(.center).padding(.top, 8)
                if item.form == "match" {
                    matching(item)
                } else {
                    QuizSingle(item: item, options: item.options, picked: $picked, checked: $checked,
                               go: at + 1 < items.count ? "Câu tiếp theo" : "Xem kết quả", onNext: next)
                }
            } else {
                Spacer()
                Text("Chưa mở được bài này.").foregroundStyle(Color.mist)
                Button("Quay lại") { dismiss() }.buttonStyle(QuietButton())
                Spacer()
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.cream)
        .background { StarField().ignoresSafeArea() }
        .onAppear(perform: speak)
        .onDisappear { Voice.stop() }
        .confirmationDialog("Thoát bài kiểm tra? Kết quả bài này sẽ không được lưu.", isPresented: $leaving, titleVisibility: .visible) {
            Button("Thoát", role: .destructive) { dismiss() }
        }
    }

    private func bar(_ done: Double) -> some View {
        Capsule().fill(.white.opacity(0.14)).frame(height: 8)
            .overlay(alignment: .leading) {
                GeometryReader { g in Capsule().fill(Color.gold).frame(width: g.size.width * done) }
            }
            .animation(.snappy, value: done)
            .accessibilityElement()
    }

    // MARK: Câu ghép cặp

    @ViewBuilder private func matching(_ item: QuizItem) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                Text("Chọn một cụm bên trái, rồi chọn nghĩa bên phải.").font(.system(size: 15)).foregroundStyle(Color.mist).padding(.bottom, 8)
                ForEach(Array(zip(item.pairs, item.options)), id: \.0.id) { a, b in
                    HStack(spacing: 12) {
                        tile(a, on: left == a.id, wrong: clash.first == a.id) { if clash.isEmpty { left = a.id } }
                        tile(b, on: false, wrong: clash.last == b.id) { join(b.id) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .modifier(QuizFrame())
        }
        .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
        Button("Câu tiếp theo") { next(!missed) }.buttonStyle(GoldButton()).disabled(matched.count < item.pairs.count)
    }

    private func tile(_ c: Choice, on: Bool, wrong: Bool, tap: @escaping () -> Void) -> some View {
        let done = matched.contains(c.id)
        let edge: Color = wrong ? .bad : done ? .good : on ? .gold : Color(hex: 0x2F4B70)
        return Button(action: tap) {
            Text(c.text).font(.system(size: 16, weight: .semibold)).multilineTextAlignment(.center)
                .padding(10).frame(maxWidth: .infinity, minHeight: 72, maxHeight: .infinity)
                .background(wrong ? Color(hex: 0x47242B) : done ? Color(hex: 0x1D3D30) : on ? Color(hex: 0x3A3428) : Color(hex: 0x112B4B), in: .rect(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(edge, lineWidth: wrong || done || on ? 1.5 : 1))
                .contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(done).opacity(done ? 0.6 : 1)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityValue(done ? "Đã ghép" : "")
    }

    private func join(_ id: String) {
        guard let l = left, clash.isEmpty else { return }
        left = nil
        if l == id {
            withAnimation(.snappy) { _ = matched.insert(id) }
        } else {
            missed = true
            withAnimation { clash = [l, id] }
            Task {
                try? await Task.sleep(for: .milliseconds(700))
                withAnimation { clash = [] }
            }
        }
    }

    // MARK: Chuyển câu và kết thúc

    private func speak() {
        if !finished, !checked, let item, item.form == "listen" { Voice.say(item.say) }
    }

    private func next(_ ok: Bool) {
        Voice.stop()
        results.append(ok)
        picked = nil
        checked = false
        left = nil
        matched = []
        missed = false
        if at + 1 < items.count {
            at += 1
            speak()
        } else {
            let e: End? = Core.call("level_end", ["n": level, "right": right, "total": items.count])
            passed = e?.passed ?? false
            finished = true
        }
    }

    private func start(_ n: Int) {
        let quiz = Self.load(n)
        level = n
        items = quiz?.questions ?? []
        at = 0
        results = []
        finished = false
        speak()
    }

    /// Cụm của những câu trả lời sai, không kể câu ghép cặp vì câu đó gồm bốn cụm.
    /// Cụm chưa học thì chỉ gọi là trả lời sai, không gọi là cần ôn lại.
    private var review: [Card] {
        let ids = zip(items, results).filter { !$1 && $0.form != "match" }.flatMap { $0.0.phrases }
        return model.library().filter { ids.contains($0.id) }
    }

    @ViewBuilder private func missedList(_ name: String, _ cards: [Card]) -> some View {
        if !cards.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mist).padding([.horizontal, .top], 20)
                ForEach(cards) { CardRow(card: $0) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 8).panel().padding(.top, 12)
        }
    }

    @ViewBuilder private var ending: some View {
        ScrollView {
            VStack(spacing: 14) {
                Moon(happy: passed, size: 120).padding(.top, 56).padding(.bottom, 20)
                Text(passed ? "Hoàn thành cấp \(level)" : "Chưa qua cấp \(level)").font(.title(34)).foregroundStyle(.white)
                Text("Đúng \(right) trên \(items.count) câu").font(.system(size: 20, weight: .semibold)).foregroundStyle(Color.gold)
                if !passed { Text("Cần đúng từ \(need) câu để mở cấp sau.").font(.system(size: 16)).foregroundStyle(Color.mist) }
                missedList("Cụm cần ôn lại", review.filter { $0.rank > 0 })
                missedList("Trả lời sai, chưa học", review.filter { $0.rank == 0 })
            }
            .multilineTextAlignment(.center)
        }
        .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
        if passed, level < last {
            Button("Cấp tiếp theo") { start(level + 1) }.buttonStyle(GoldButton())
        } else if !passed {
            Button("Làm lại") { start(level) }.buttonStyle(GoldButton())
        }
        Button(passed && level < last ? "Để sau" : "Về bản đồ") { dismiss() }.buttonStyle(QuietButton())
    }
}

/// Câu bốn đáp án, dùng cho bài kiểm tra và phần học từ.
struct QuizSingle: View {
    let item: QuizItem
    let options: [Choice]
    @Binding var picked: String?
    @Binding var checked: Bool
    /// Chữ trên nút sau khi đã kiểm tra.
    let go: String
    let onNext: (Bool) -> Void

    private var wasRight: Bool { picked == item.answer }

    var body: some View {
        VStack(spacing: 16) { content }
    }

    @ViewBuilder private var content: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 12) {
                    prompt(item).frame(maxWidth: .infinity, minHeight: 88).padding(.bottom, 4)
                    ForEach(Array(options.enumerated()), id: \.element.id) { i, o in option(i, o, item) }
                }
                .modifier(QuizFrame())
            }
            .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
            .onChange(of: checked) { _, now in if now { withAnimation { reader.scrollTo(item.answer) } } }
        }
        // Lời giải nằm dưới danh sách, không đè lên đáp án.
        if checked {
            HStack(spacing: 14) {
                Moon(happy: wasRight)
                VStack(alignment: .leading, spacing: 4) {
                    Text(wasRight ? "Chính xác!" : "Chưa đúng, cố lên!").font(.system(size: 17, weight: .bold)).foregroundStyle(wasRight ? Color.good : .bad)
                    Text(item.why).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14).panel()
        }
        Button(checked ? go : "Kiểm tra") {
            if checked { onNext(wasRight) } else { withAnimation(.snappy) { checked = true } }
        }
        .buttonStyle(GoldButton()).disabled(picked == nil)
    }

    @ViewBuilder private func prompt(_ item: QuizItem) -> some View {
        if item.form == "listen" {
            Button { Voice.say(item.say) } label: {
                Image(systemName: "speaker.wave.2.fill").font(.system(size: 30, weight: .semibold)).foregroundStyle(Color.gold)
                    .frame(width: 88, height: 88).background(Color.chip, in: .circle)
                    .overlay(Circle().strokeBorder(Color.gold, lineWidth: 2))
            }
            .accessibilityLabel("Nghe lại")
        } else {
            VStack(spacing: 8) {
                Text(item.prompt).font(.system(size: item.form == "fill" ? 22 : 30, weight: .bold)).foregroundStyle(.white)
                if !item.hint.isEmpty { Text(item.hint).font(.system(size: 15)).foregroundStyle(Color.mist) }
            }
            .multilineTextAlignment(.center)
        }
    }

    private func option(_ i: Int, _ o: Choice, _ item: QuizItem) -> some View {
        let good = checked && o.id == item.answer
        let bad = checked && o.id == picked && !good
        let on = !checked && o.id == picked
        let mark: Color? = good ? .good : bad ? .bad : on ? .gold : nil
        return Button { if !checked { picked = o.id } } label: {
            HStack(spacing: 12) {
                Text(["A", "B", "C", "D"][min(i, 3)]).font(.system(size: 15, weight: .bold)).foregroundStyle(mark == nil ? Color.cream : Color.ink)
                    .frame(width: 34, height: 34).background(mark ?? Color(hex: 0x3B5270), in: .circle)
                    .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 1))
                Text(o.text).font(.system(size: 17, weight: .semibold)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if good { Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(Color.good) }
                if bad { Image(systemName: "xmark.circle.fill").font(.system(size: 20)).foregroundStyle(Color.bad) }
            }
            .padding(.horizontal, 14).padding(.vertical, 14).frame(maxWidth: .infinity, minHeight: 64)
            .background(good ? Color(hex: 0x1D3D30) : bad ? Color(hex: 0x47242B) : on ? Color(hex: 0x3A3428) : Color(hex: 0x112B4B), in: .rect(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(mark ?? Color(hex: 0x2F4B70), lineWidth: mark == nil ? 1 : 1.5))
            .contentShape(.rect)
        }
        .buttonStyle(.plain).id(o.id)
        .accessibilityAddTraits(o.id == picked ? .isSelected : [])
        .accessibilityValue(good ? "Đáp án đúng" : bad ? "Bạn chọn sai" : "")
    }
}
