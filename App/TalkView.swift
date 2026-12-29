import SwiftUI

/// Nền của phần luyện nói: để rõ cho kính có cái mà nhìn xuyên, riêng phía trên phủ mờ để đọc được chữ.
private struct TalkSky: ViewModifier {
    func body(content: Content) -> some View {
        content.background {
            NightSky(full: true, strength: 0.85)
                .overlay(alignment: .top) {
                    LinearGradient(colors: [Color(dark: 0x060C1C, light: 0xDDE9F7).opacity(0.86), .clear], startPoint: UnitPoint(x: 0.5, y: 0.6), endPoint: .bottom)
                        .frame(height: 210)
                }
                .ignoresSafeArea()
        }
    }
}

extension View {
    func talkSky() -> some View { modifier(TalkSky()) }
}

/// Mục Luyện nói trong thẻ Luyện tập: gõ chủ đề để soạn bài, hoặc chọn bài có sẵn.
struct TalkHome: View {
    @State private var topic = ""
    @State private var busy = false
    @State private var problem = ""
    @State private var opened: Talk?
    @State private var made = TalkBook.made
    @State private var done = TalkBook.done
    @State private var keying = false
    @State private var ready = AI.ready
    @State private var challenge = ChallengeSave.load()
    @State private var challenging = false
    @FocusState private var typing: Bool

    private let ideas = ["Đi chợ", "Hỏi đường", "Cuối tuần"]
    private var trimmed: String { topic.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Hai mục sau chỉ dùng khi chụp ảnh kiểm tra.
    init(topic: String = "", problem: String = "") {
        _topic = State(initialValue: topic)
        _problem = State(initialValue: problem)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ChallengeEntry(save: challenge) { challenging = true }
                if ready { composer } else { needsKey }
                if !made.isEmpty { list("Bài bạn đã soạn", made) }
                list("Bài có sẵn, không cần mạng", TalkBook.bundled)
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 20)
        }
        .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
        .fullScreenCover(item: $opened, onDismiss: refresh) { TalkCover(talk: $0) }
        .fullScreenCover(isPresented: $challenging, onDismiss: refresh) { ChallengeView(run: ChallengeRun()) { challenging = false } }
        .sheet(isPresented: $keying, onDismiss: { ready = AI.ready }) {
            NavigationStack { KeyView().toolbar { Button("Đóng") { keying = false } } }
        }
        .onAppear {
            ready = AI.ready
            refresh()
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Field(name: "Bạn muốn nói về chuyện gì?", text: $topic, hint: "Ví dụ: rủ bạn đi cà phê sau giờ làm", lines: 2...3)
                .focused($typing)
                .onChange(of: topic) { _, now in if now.count > TalkWriter.longest { topic = String(now.prefix(TalkWriter.longest)) } }
            Flow(gap: 8) {
                ForEach(ideas, id: \.self) { idea in Button { topic = idea } label: { Chip(text: idea, on: topic == idea) }.buttonStyle(.plain) }
            }
            if !problem.isEmpty {
                Label(problem, systemImage: "exclamationmark.triangle.fill").font(.system(size: 15)).foregroundStyle(Color.bad)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(action: compose) {
                if busy {
                    HStack(spacing: 10) {
                        ProgressView().tint(Color.ink)
                        Text("Đang soạn…")
                    }
                } else {
                    Text(problem.isEmpty ? "Soạn hội thoại" : "Thử lại")
                }
            }
            .buttonStyle(GoldButton()).disabled(busy || trimmed.count < 2)
            Text("Chủ đề được gửi tới Google để soạn bài, nên đừng viết tên thật hay chuyện riêng. Giọng của bạn không gửi đi đâu.")
                .font(.system(size: 14)).foregroundStyle(Color.mist)
        }
        .padding(20).glass()
    }

    private var needsKey: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Muốn soạn bài theo chủ đề của bạn?").font(.system(size: 17, weight: .semibold))
            Text("Cần khóa AI miễn phí của Google và cần mạng. Các bài có sẵn dưới đây luyện được ngay.")
                .font(.system(size: 15)).foregroundStyle(Color.mist)
            Button { keying = true } label: { Label("Nhập khóa AI miễn phí", systemImage: "key.fill") }.buttonStyle(QuietButton())
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading).glass()
    }

    private func list(_ name: String, _ talks: [Talk]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(name).font(.system(size: 16, weight: .semibold)).frosted()
            VStack(spacing: 0) {
                ForEach(Array(talks.enumerated()), id: \.element.id) { i, t in
                    if i > 0 { Divider().overlay(Color.line.opacity(0.6)) }
                    Button { opened = t } label: { row(t) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            if t.made {
                                Button("Xóa bài này", systemImage: "trash", role: .destructive) {
                                    TalkBook.remove(t)
                                    refresh()
                                }
                            }
                        }
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 4).glass(dense: true)
        }
    }

    private func row(_ t: Talk) -> some View {
        HStack(spacing: 12) {
            Image(systemName: t.icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.gold)
                .frame(width: 40, height: 40).background(Color.chip, in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title).font(.system(size: 16, weight: .semibold))
                Text("\(t.mine) câu của bạn").font(.system(size: 14)).foregroundStyle(Color.mist)
            }
            Spacer(minLength: 0)
            if done[t.id] != nil {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 18)).foregroundStyle(Color.good).accessibilityLabel("Đã nói xong")
            }
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.dim)
        }
        .frame(minHeight: 64).contentShape(.rect)
    }

    private func refresh() {
        made = TalkBook.made
        done = TalkBook.done
        challenge = ChallengeSave.load()
    }

    private func compose() {
        typing = false
        problem = ""
        busy = true
        Task {
            defer { busy = false }
            do {
                let talk = try await TalkWriter.write(trimmed)
                TalkBook.keep(talk)
                refresh()
                opened = talk
            } catch { problem = error.localizedDescription }
        }
    }
}

/// Xem trước bài rồi luyện, trong cùng một màn mở kín.
struct TalkCover: View {
    @Environment(\.dismiss) private var dismiss
    @State private var talk: Talk
    @State private var speaking = false
    @State private var busy = false
    @State private var problem = ""

    init(talk: Talk) { _talk = State(initialValue: talk) }

    var body: some View {
        Group {
            if speaking {
                TalkView(run: TalkRun(talk)) { dismiss() }
            } else {
                preview
            }
        }
        .foregroundStyle(Color.cream)
        .talkSky()
    }

    private var preview: some View {
        VStack(spacing: 12) {
            TopBar(title: talk.made ? "Bài vừa soạn" : "Bài có sẵn") { dismiss() }
            ScrollView {
                VStack(spacing: 16) {
                    Text(talk.title).font(.title(32)).foregroundStyle(Color.snow).multilineTextAlignment(.center)
                    Text("\(talkPartner) đóng vai \(talk.partner). Bạn có \(talk.mine) câu.").font(.system(size: 16)).foregroundStyle(Color.mist)
                        .multilineTextAlignment(.center)
                    VStack(spacing: 0) {
                        ForEach(Array(talk.lines.enumerated()), id: \.offset) { i, l in
                            if i > 0 { Divider().overlay(Color.line.opacity(0.6)) }
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(l.me ? "Bạn" : talkPartner).font(.system(size: 14, weight: .semibold)).foregroundStyle(l.me ? Color.gold : .mist)
                                    .frame(width: 40, alignment: .leading)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(l.en).font(.system(size: 16, weight: .semibold))
                                    Text(l.vi).font(.system(size: 14)).foregroundStyle(Color.mist)
                                }
                                .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 10).accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.horizontal, 20).padding(.vertical, 6).glass(dense: true).opacity(busy ? 0.5 : 1)
                    if !problem.isEmpty { Text(problem).font(.system(size: 15)).foregroundStyle(Color.bad).frosted() }
                }
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden).shadowRoom()
            if talk.made, AI.ready {
                HStack(spacing: 12) {
                    Button { again(easier: false) } label: { Label("Soạn lại", systemImage: "arrow.clockwise").frame(maxWidth: .infinity) }
                    Button { again(easier: true) } label: { Label("Dễ hơn", systemImage: "tortoise.fill").frame(maxWidth: .infinity) }
                }
                .buttonStyle(QuietButton()).disabled(busy)
            }
            Button(action: start) {
                if busy { ProgressView().tint(Color.ink) } else { Text("Bắt đầu nói") }
            }
            .buttonStyle(GoldButton()).disabled(busy)
        }
        .padding(20)
    }

    /// Bài có sẵn chưa kèm phiên âm, nên hỏi lõi trước khi bắt đầu.
    private func start() {
        problem = ""
        busy = true
        Task {
            defer { busy = false }
            if talk.lines.contains(where: { $0.me && ($0.ipa ?? "").isEmpty }) {
                let checked = await TalkBook.check(title: talk.title, lines: talk.lines)
                guard checked.error == nil else {
                    problem = "Không mở được bài này. Bạn chọn bài khác nhé."
                    return
                }
                talk.lines = checked.lines
            }
            speaking = true
        }
    }

    private func again(easier: Bool) {
        problem = ""
        busy = true
        Task {
            defer { busy = false }
            do {
                let new = try await TalkWriter.write(talk.title, easier: easier, old: talk)
                TalkBook.keep(new)
                talk = new
            } catch { problem = error.localizedDescription }
        }
    }
}

/// Tên người nói chuyện cùng, đi theo giọng đang đọc.
private var talkPartner: String { VoiceKind.partner == .michael ? "Ben" : "Anna" }

/// Màn luyện: người kia nói, app đọc mẫu, người học nói theo tới khi đạt.
struct TalkView: View {
    @StateObject private var run: TalkRun
    @Environment(\.scenePhase) private var phase
    private let still: Bool
    private let close: () -> Void

    /// `still` chỉ dùng khi chụp ảnh kiểm tra: giữ nguyên bước đã đặt sẵn.
    init(run: @autoclosure @escaping () -> TalkRun, still: Bool = false, close: @escaping () -> Void) {
        _run = StateObject(wrappedValue: run())
        self.still = still
        self.close = close
    }

    var body: some View {
        VStack(spacing: 8) {
            TopBar(title: run.step == .finished ? "Kết quả" : run.talk.title, close: close)
            if run.step == .finished {
                ending
            } else {
                lamps
                ScrollView { talking.padding(.vertical, 4) }.scrollIndicators(.hidden).shadowRoom().scrollBounceBehavior(.basedOnSize)
                controls
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
        .foregroundStyle(Color.cream)
        .animation(.snappy, value: run.step)
        .task {
            guard !still else { return }
            run.begin()
            await Grader.shared.warm()
            // Đọc sẵn các câu sau để hội thoại không bị khựng.
            for l in run.talk.lines.dropFirst(2) where !Task.isCancelled {
                await Voice.prepare(l.en, ipa: l.ipa ?? "", voice: l.me ? .chosen : .partner)
            }
        }
        .onChange(of: phase) { _, now in if now == .background { run.pause() } }
        .onDisappear { run.leave() }
    }

    private var lamps: some View {
        HStack(spacing: 10) {
            ForEach(0..<run.talk.mine, id: \.self) { i in
                Circle().fill(i < run.passed ? Color.glow : .lamp)
                    .overlay(Circle().strokeBorder(i <= run.passed ? Color.rim : .edge, lineWidth: i == run.passed ? 2.5 : 1.5))
                    .frame(width: 20, height: 20)
                    .shadow(color: i < run.passed ? .glow.opacity(0.7) : .clear, radius: 7)
            }
            Spacer(minLength: 0)
            Text("Câu \(min(run.passed + 1, run.talk.mine)) trên \(run.talk.mine)").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mist)
        }
        .padding(.bottom, 4)
        .accessibilityElement(children: .ignore).accessibilityLabel("Đã qua \(run.passed) trên \(run.talk.mine) câu")
    }

    // MARK: Hội thoại

    private var talking: some View {
        VStack(spacing: 14) {
            if run.line.me {
                if run.at > 0, run.step != .fix || run.score == nil { bubble(run.talk.lines[run.at - 1], translated: true) }
                mine
                if run.step == .fix, let p = run.score { fixes(p) }
            } else {
                if run.at > 1 {
                    bubble(run.talk.lines[run.at - 2])
                    said(run.talk.lines[run.at - 1])
                }
                bubble(run.line, translated: true, live: true)
                if run.at + 1 < run.talk.lines.count { upcoming(run.talk.lines[run.at + 1]) }
            }
        }
    }

    private func bubble(_ l: Talk.Line, translated: Bool = false, live: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(talkPartner).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.gold)
            Text(l.en).font(.system(size: 18, weight: .semibold))
            if translated { Text(l.vi).font(.system(size: 15)).foregroundStyle(Color.mist) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 18).padding(.vertical, 14)
        .glass(in: Self.corner(leading: true), edge: live ? .rim : nil)
        .frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 36)
        .accessibilityElement(children: .combine)
    }

    /// Cho xem trước câu sắp phải nói. Khi đang ẩn chữ thì chỉ cho xem nghĩa.
    private func upcoming(_ l: Talk.Line) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("CÂU TIẾP THEO CỦA BẠN").font(.system(size: 13, weight: .bold)).tracking(0.6).foregroundStyle(Color.label)
            Text(run.hidden ? l.vi : l.en).font(.system(size: 16)).foregroundStyle(Color.mist)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 18).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading).glass(28)
        .accessibilityElement(children: .combine)
    }

    private func said(_ l: Talk.Line) -> some View {
        let last = run.results.last
        return VStack(alignment: .leading, spacing: 4) {
            Label(last?.score.map { "Bạn · \($0) điểm" } ?? "Bạn · để sau", systemImage: last?.score == nil ? "clock" : "checkmark")
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(last?.score == nil ? Color.gold : .good)
            Text(l.en).font(.system(size: 18, weight: .semibold))
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 18).padding(.vertical, 14)
        .glass(in: Self.corner(leading: false), tint: last?.score == nil ? nil : Color.goodBack.opacity(0.66))
        .frame(maxWidth: .infinity, alignment: .trailing).padding(.leading, 36)
        .accessibilityElement(children: .combine)
    }

    /// Bong bóng tròn, chỉ một góc dưới nhọn hơn về phía người nói.
    private static func corner(leading: Bool) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 28, bottomLeadingRadius: leading ? 10 : 28, bottomTrailingRadius: leading ? 28 : 10,
                               topTrailingRadius: 28, style: .continuous)
    }

    private var mine: some View {
        let veiled = run.hidden && run.score == nil
        return VStack(spacing: 10) {
            Text("CÂU CỦA BẠN").font(.system(size: 13, weight: .bold)).tracking(0.8).foregroundStyle(Color.label)
            if let p = run.score {
                Text(p.ok ? "\(p.score) điểm, đạt" : "\(p.score) điểm, cần 80").font(.system(size: 16, weight: .bold)).foregroundStyle(p.ok ? Color.good : .gold)
            }
            if veiled {
                Text(run.line.vi).font(.title(26)).foregroundStyle(Color.snow)
                Text("Nghe rồi nói lại bằng tiếng Anh").font(.system(size: 15)).foregroundStyle(Color.mist)
            } else {
                PhraseMarks(text: run.line.en, words: run.score?.words ?? [])
                if run.score == nil { Text(run.line.vi).font(.system(size: 15)).foregroundStyle(Color.mist) }
            }
            status
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        .padding(20).frame(maxWidth: .infinity)
        .glass(in: RoundedRectangle(cornerRadius: 32, style: .continuous), edge: run.step == .listening ? .rim : nil)
    }

    @ViewBuilder private var status: some View {
        switch run.step {
        case .model: Label("Đang đọc mẫu", systemImage: "speaker.wave.2.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.gold)
        case .listening: Waves()
        case .grading: ProgressView("Đang chấm…")
        default:
            if !run.problem.isEmpty { Text(run.problem).font(.system(size: 15)).foregroundStyle(Color.bad) }
        }
    }

    private func fixes(_ p: Pronunciation) -> some View {
        let list = p.fixes ?? []
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Moon(happy: false, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(list.isEmpty ? "Đọc rõ hơn chút nữa nhé" : "Sửa \(list.count) chỗ rồi nói lại nhé").font(.system(size: 17, weight: .bold))
                    Text("Lần thử thứ \(run.tries)").font(.system(size: 14)).foregroundStyle(Color.mist)
                }
            }
            FixRows(list: list, hear: run.hear(word:))
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading).glass(dense: true)
    }

    // MARK: Điều khiển

    private var controls: some View {
        VStack(spacing: 14) {
            if run.line.me { helpers }
            Button(action: press) {
                Image(systemName: symbol).font(.system(size: 28, weight: .semibold)).foregroundStyle(waiting ? Color.gold : .ink)
                    .frame(width: 76, height: 76).background(waiting ? Color.chip : .glow, in: .circle)
                    .overlay(Circle().strokeBorder(waiting ? Color.edge : .clear, lineWidth: 2))
                    .shadow(color: .glow.opacity(run.step == .listening ? 0.9 : 0.25), radius: run.step == .listening ? 26 : 10)
            }
            .buttonStyle(.plain).allowsHitTesting(!waiting).accessibilityLabel(prompt)
            HStack(spacing: 12) {
                Text(prompt).font(.system(size: 16, weight: .semibold)).frosted()
                if run.canSkip { Button("Để sau") { run.skip() }.buttonStyle(QuietButton()) }
            }
        }
        .padding(.top, 8)
    }

    private var helpers: some View {
        HStack(spacing: 12) {
            if run.step == .fix {
                Button { run.hear() } label: { Label("Nghe mẫu", systemImage: "speaker.wave.2.fill").frame(maxWidth: .infinity) }
                if run.recorded {
                    Button { run.hearMyself() } label: { Label("Giọng của tôi", systemImage: "person.wave.2.fill").frame(maxWidth: .infinity) }
                } else {
                    Button { run.hear(slow: true) } label: { Label("Nghe chậm", systemImage: "tortoise.fill").frame(maxWidth: .infinity) }
                }
            } else {
                Button { run.slower() } label: { Label("Nghe chậm", systemImage: "tortoise.fill").frame(maxWidth: .infinity) }
                    .disabled([.grading, .passed].contains(run.step))
                Button { run.hidden.toggle() } label: {
                    Label(run.hidden ? "Hiện chữ" : "Ẩn chữ", systemImage: run.hidden ? "eye.fill" : "eye.slash.fill").frame(maxWidth: .infinity)
                }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .buttonStyle(QuietButton())
    }

    /// Đang tới lượt app, chưa cần bấm gì.
    private var waiting: Bool { [.partner, .model, .grading, .passed].contains(run.step) }

    private var symbol: String {
        switch run.step {
        case .partner, .model: "speaker.wave.2.fill"
        case .grading: "waveform"
        case .passed: "checkmark"
        case .listening: "stop.fill"
        case .paused: "play.fill"
        case .fix, .finished: "mic.fill"
        }
    }

    private var prompt: String {
        switch run.step {
        case .partner: "\(talkPartner) đang nói"
        case .model: "Nghe hết câu rồi nói theo"
        case .listening: "Đang nghe bạn nói"
        case .grading: "Đang chấm"
        case .passed: "Đạt rồi, nghe \(talkPartner) trả lời nhé"
        case .paused: "Bấm để tiếp tục"
        case .fix, .finished: "Bấm để nói lại"
        }
    }

    private func press() {
        switch run.step {
        case .listening: run.stop()
        case .paused: run.resume()
        case .fix: run.listen()
        default: break
        }
    }

    // MARK: Kết quả

    private var ending: some View {
        let later = run.results.filter { $0.score == nil }.count
        return VStack(spacing: 14) {
            ScrollView {
                VStack(spacing: 14) {
                    Moon(happy: true, size: 96).padding(.top, 12)
                    Text("Bạn đã nói hết bài").font(.title(32)).foregroundStyle(Color.snow)
                    Text("\(run.results.count - later) câu đạt" + (later > 0 ? ", \(later) câu để sau" : "") + ", \(run.results.map(\.tries).reduce(0, +)) lần nói").font(.system(size: 16)).foregroundStyle(Color.mist)
                    VStack(spacing: 0) {
                        ForEach(Array(run.results.enumerated()), id: \.element.id) { i, r in
                            if i > 0 { Divider().overlay(Color.line.opacity(0.6)) }
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(r.text).font(.system(size: 16, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                                    Text("Nói \(r.tries) lần").font(.system(size: 14)).foregroundStyle(Color.mist)
                                }
                                Spacer(minLength: 0)
                                Text(r.score.map(String.init) ?? "Để sau").font(.system(size: r.score == nil ? 15 : 18, weight: .bold)).foregroundStyle(r.score == nil ? Color.gold : .good)
                            }
                            .padding(.vertical, 12).accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.horizontal, 20).glass(dense: true)
                }
                .multilineTextAlignment(.leading)
            }
            .scrollIndicators(.hidden).shadowRoom().scrollBounceBehavior(.basedOnSize)
            Button("Nói lại, không nhìn chữ") { run.begin(hidden: true) }.buttonStyle(GoldButton())
            Button(action: close) { Text("Xong").frame(maxWidth: .infinity) }.buttonStyle(QuietButton())
        }
    }
}

/// Những chỗ cần sửa, mỗi hàng một âm kèm cách sửa. Bấm vào thì nghe từ đó.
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
                        Text(f.tip).font(.system(size: 14)).foregroundStyle(Color.mist).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "speaker.wave.2.fill").foregroundStyle(Color.gold)
                }
                .multilineTextAlignment(.leading).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint("Nghe từ này")
        }
    }
}

/// Sóng âm nhấp nhô khi đang nghe. Đứng yên khi bật Giảm chuyển động.
struct Waves: View {
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.08, paused: still)) { t in
            let now = t.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<25, id: \.self) { i in
                    Capsule().fill(Color.rim).frame(width: 4, height: 8 + 28 * abs(sin(now * 3 + Double(i) * 0.9) * cos(Double(i) * 0.5)))
                }
            }
            .frame(height: 40)
        }
        .accessibilityHidden(true)
    }
}
