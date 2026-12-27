import SwiftUI
import Translation

/// Bài đọc mỗi ngày: chạm chữ nào thì hiện nghĩa chữ đó, cuối bài có câu hỏi đọc hiểu.
struct ReadingView: View {
    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State private var page: ReadingPage?
    @State private var picks: [Int: Int] = [:]
    @State private var tapped: Tapped?
    @State private var busy = false
    @State private var problem = ""
    /// Chỉ dùng khi chụp ảnh kiểm tra: chạm sẵn một chữ, hoặc cuộn xuống câu hỏi.
    var tap: String?
    var atQuiz = false

    struct Tapped: Identifiable {
        let id = UUID()
        let word, paragraph: String
        let card: Card?
        let gloss: String?
    }

    private var reading: Reading? { page?.reading }
    private var answered: Bool { reading.map { picks.count == $0.questions.count } ?? false }
    private var right: Int { reading?.questions.enumerated().filter { picks[$0.offset] == $0.element.answer }.count ?? 0 }

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                TopBar(title: "Bài đọc hôm nay") { dismiss() }
                if let page, let r = reading {
                    ScrollViewReader { reader in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 20) {
                                article(r, page)
                                quiz(r).id("quiz")
                                footer
                            }
                            .padding(.bottom, 20)
                        }
                        .scrollIndicators(.hidden)
                        .onAppear { if atQuiz { Task { reader.scrollTo("quiz", anchor: .top) } } }
                    }
                } else {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
            }
            .padding(.horizontal, 20).padding(.top, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(Color.cream)
            .night()
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $tapped, onDismiss: refresh) { WordSheet(tapped: $0) }
        }
        .onAppear(perform: open)
        .onDisappear { Voice.stop() }
    }

    // MARK: Mở bài

    private func open() {
        guard page == nil else { return }
        if let r = Reader.saved() { show(r) } else { load(next: false) }
        if atQuiz { picks = [0: reading?.questions[0].answer ?? 0, 1: ((reading?.questions[1].answer ?? 0) + 1) % 4] }
        if let tap, let p = page {
            for (i, para) in p.layout.enumerated() {
                if let w = para.first(where: { tap == "phrase" ? !$0.id.isEmpty : clean($0.t).lowercased() == tap }) {
                    self.touch(w, in: i)
                    return
                }
            }
        }
    }

    private func load(next: Bool) {
        page = Core.call("reading", ["next": next])
        picks = [:]
    }

    /// Bài do AI viết: lõi chỉ đánh dấu các cụm thật sự có trong bài.
    private func show(_ r: Reading) {
        var p: ReadingPage? = Core.call("layout", ["paragraphs": r.paragraphs, "ids": r.ids])
        p?.reading = r
        page = p
        picks = [:]
    }

    private func refresh() {
        // Cụm vừa được đưa vào hôm nay cần đổi trạng thái, còn câu đã trả lời thì giữ.
        guard let r = reading else { return }
        let kept = picks
        show(r)
        picks = kept
    }

    // MARK: Bài đọc

    private func article(_ r: Reading, _ page: ReadingPage) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(r.topic == "ai" ? "AI viết · \(r.level)" : "\(r.level) · \(categories.first { r.topic.hasPrefix($0.id) }?.name ?? "")")
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.mist)
            Text(r.title).font(.title(30)).foregroundStyle(.white)
            Text(r.titleVi).font(.system(size: 15)).foregroundStyle(Color.mist)
            ForEach(Array(page.layout.enumerated()), id: \.0) { i, words in
                Text(marked(words, i)).font(.system(size: 19, design: .serif)).lineSpacing(7)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Chữ là liên kết nên mặc định theo màu nhấn, để màu chữ thường ở đây cho dễ đọc.
            .tint(.cream)
            .environment(\.openURL, OpenURLAction { url in
                let at = url.lastPathComponent.split(separator: "-").compactMap { Int($0) }
                if at.count == 2, page.layout.indices.contains(at[0]), page.layout[at[0]].indices.contains(at[1]) {
                    touch(page.layout[at[0]][at[1]], in: at[0])
                }
                return .handled
            })
            Text("Chạm chữ nào để xem nghĩa chữ đó. Chữ vàng là cụm trong kho của bạn.").font(.system(size: 14)).foregroundStyle(Color.mist)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(QuizFrame())
    }

    private func marked(_ words: [WordMark], _ para: Int) -> AttributedString {
        var out = AttributedString()
        for (i, w) in words.enumerated() {
            if i > 0 { out += AttributedString(" ") }
            var s = AttributedString(w.t)
            s.link = URL(string: "chu://w/\(para)-\(i)")
            s.underlineStyle = Text.LineStyle(pattern: .solid, color: .clear)
            s.foregroundColor = w.id.isEmpty ? .cream : .gold
            if !w.id.isEmpty { s.inlinePresentationIntent = .stronglyEmphasized }
            out += s
        }
        return out
    }

    private func clean(_ w: String) -> String {
        let s = w.trimmingCharacters(in: .punctuationCharacters.union(.symbols))
        return s.replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "'s", with: "")
    }

    private func touch(_ w: WordMark, in para: Int) {
        guard let page, let r = reading else { return }
        let word = clean(w.t)
        guard !word.isEmpty else { return }
        let gloss = r.gloss.first { $0.word.caseInsensitiveCompare(word) == .orderedSame }
        tapped = Tapped(word: word, paragraph: r.paragraphs[para], card: page.cards.first { $0.id == w.id }, gloss: gloss?.vi)
    }

    // MARK: Câu hỏi

    private func quiz(_ r: Reading) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Câu hỏi đọc hiểu").font(.title(26)).foregroundStyle(.white)
            ForEach(Array(r.questions.enumerated()), id: \.0) { i, q in
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(i + 1). \(q.question)").font(.system(size: 17, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(q.options.enumerated()), id: \.0) { n, o in option(i, n, o, q) }
                    if picks[i] != nil {
                        Text(q.why).font(.system(size: 15)).foregroundStyle(picks[i] == q.answer ? Color.good : .bad)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(QuizFrame())
    }

    private func option(_ i: Int, _ n: Int, _ text: String, _ q: Reading.Quiz) -> some View {
        let pick = picks[i]
        let good = pick != nil && n == q.answer
        let bad = pick == n && !good
        return Button {
            guard picks[i] == nil else { return }
            withAnimation(.snappy) { picks[i] = n }
            if answered, let r = reading { model.change("reading_done", ["id": r.id]) }
        } label: {
            HStack(spacing: 12) {
                Text(text).font(.system(size: 16)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if good { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.good) }
                if bad { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.bad) }
            }
            .padding(.horizontal, 14).padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 50)
            .background(good ? Color(hex: 0x1D3D30) : bad ? Color(hex: 0x47242B) : Color(hex: 0x112B4B), in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(good ? Color.good : bad ? .bad : Color(hex: 0x2F4B70), lineWidth: 1.5))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(good ? "Đáp án đúng" : bad ? "Bạn chọn sai" : "")
    }

    // MARK: Cuối bài

    private var footer: some View {
        VStack(spacing: 14) {
            if answered {
                HStack(spacing: 14) {
                    Moon(happy: right * 2 >= picks.count)
                    Text("Đã đọc xong, đúng \(right) trên \(picks.count) câu.").font(.system(size: 17, weight: .bold))
                    Spacer(minLength: 0)
                }
                .padding(14).panel()
                Button("Về Hôm nay") { dismiss() }.buttonStyle(GoldButton())
            }
            if !problem.isEmpty { Text(problem).font(.system(size: 15)).foregroundStyle(Color.bad) }
            HStack(spacing: 10) {
                Button {
                    Reader.forget()
                    load(next: true)
                } label: { Text("Bài khác").frame(maxWidth: .infinity) }
                if AI.ready {
                    Button(action: write) {
                        Group { if busy { ProgressView() } else { Text("AI viết bài mới") } }.frame(maxWidth: .infinity)
                    }
                }
            }
            .buttonStyle(QuietButton()).disabled(busy)
            if AI.ready {
                Text("AI viết bài từ các cụm bạn học hôm nay.").font(.system(size: 14)).foregroundStyle(Color.mist)
            }
        }
    }

    private func write() {
        let cards = Array((model.today.new + model.today.due).prefix(10))
        busy = true
        problem = ""
        Task {
            defer { busy = false }
            do { show(try await Reader.write(cards, level: model.today.level)) } catch { problem = error.localizedDescription }
        }
    }
}

/// Nghĩa của chữ vừa chạm.
private struct WordSheet: View {
    let tapped: ReadingView.Tapped
    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State private var meaning: Meaning?
    @State private var problem = ""
    @State private var translating = false
    @State private var adding = false
    @State private var added = false

    private var title: String { tapped.card?.text ?? tapped.word }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    Text(title).font(.title(30)).foregroundStyle(.white)
                    Spacer()
                    Button { Voice.say(title) } label: {
                        Image(systemName: "speaker.wave.2.fill").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.gold)
                            .frame(width: 48, height: 48).background(Color.chip, in: .circle)
                    }
                    .accessibilityLabel("Nghe")
                }
                if let c = tapped.card { phrase(c) } else { word }
            }
            .padding(24)
        }
        .foregroundStyle(Color.cream)
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        .presentationBackground(Color.panel)
        .task { await look() }
        .modifier(AppleTranslation(text: tapped.word, shown: $translating))
        .fullScreenCover(isPresented: $adding, onDismiss: { dismiss() }) { AddWord(text: meaning?.base ?? tapped.word, auto: true) }
    }

    @ViewBuilder private func phrase(_ c: Card) -> some View {
        if !c.ipa.isEmpty { Text(c.ipa).font(.system(size: 17)).foregroundStyle(Color.mist) }
        Text(c.en).font(.system(size: 19)).foregroundStyle(Color.gold)
        Text(c.vi).font(.system(size: 17))
        if c.rank > 0 {
            Text(rankNames[min(c.rank, rankNames.count - 1)]).font(.system(size: 15)).foregroundStyle(Color.mist)
        } else if added || model.today.new.contains(where: { $0.id == c.id }) {
            Label("Có trong danh sách hôm nay", systemImage: "checkmark.circle.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.good)
        } else {
            Button("Học cụm này hôm nay") {
                model.change("promote", ["id": c.id])
                added = true
            }
            .buttonStyle(GoldButton())
        }
    }

    @ViewBuilder private var word: some View {
        if let g = tapped.gloss { Text(g).font(.system(size: 19)).foregroundStyle(Color.gold) }
        if let m = meaning {
            if tapped.gloss == nil, !m.vi.isEmpty { Text(m.vi).font(.system(size: 19)).foregroundStyle(Color.gold) }
            if m.base.caseInsensitiveCompare(tapped.word) != .orderedSame { Text("Dạng gốc: \(m.base)").font(.system(size: 15)).foregroundStyle(Color.mist) }
            Text(m.en).font(.system(size: 17))
        } else if !problem.isEmpty {
            Text(problem).font(.system(size: 15)).foregroundStyle(Color.mist)
        } else if tapped.gloss == nil {
            ProgressView()
        }
        if #available(iOS 17.4, *) {
            Button { translating = true } label: { Label("Dịch bằng iPhone", systemImage: "translate") }.buttonStyle(QuietButton())
        }
        Button { adding = true } label: { Label("Thêm vào từ của tôi", systemImage: "plus") }.buttonStyle(QuietButton())
    }

    private func look() async {
        // Chữ đã có nghĩa viết sẵn thì không cần mạng.
        guard tapped.card == nil, tapped.gloss == nil else { return }
        do { meaning = try await Reader.meaning(tapped.word, in: tapped.paragraph) } catch { problem = error.localizedDescription }
    }
}

/// Bảng dịch có sẵn của iPhone, miễn phí, từ iOS 17.4.
private struct AppleTranslation: ViewModifier {
    let text: String
    @Binding var shown: Bool

    func body(content: Content) -> some View {
        if #available(iOS 17.4, *) {
            content.translationPresentation(isPresented: $shown, text: text)
        } else {
            content
        }
    }
}
