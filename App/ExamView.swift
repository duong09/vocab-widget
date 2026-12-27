import SwiftUI

// MARK: - Dữ liệu

struct ExamOption: Decodable, Identifiable, Hashable {
    let k, t: String
    var id: String { k }
}

struct ExamQuestion: Decodable, Identifiable {
    let n: Int
    let head, q, type, why: String
    let options: [ExamOption]
    let answer: [String]
    var id: Int { n }
    /// Danh sách tiêu đề hay từ cho sẵn, dài quá để làm nút.
    var long: Bool { type == "pick" && options.contains { !$0.t.isEmpty } }

    func text(_ key: String) -> String {
        guard let o = options.first(where: { $0.k == key }), !o.t.isEmpty else { return key }
        return "\(o.k). \(o.t)"
    }
}

struct ExamGroup: Decodable {
    let title: String
    let text: [String]
    let questions: [ExamQuestion]
}

struct Exam: Decodable {
    struct Part: Decodable {
        let name: String
        let minutes: Int
        let groups: [ExamGroup]
    }

    struct Page {
        let part: Int
        let group: ExamGroup
    }

    let id, title: String
    let minutes: Int
    let parts: [Part]

    /// Mỗi trang là một bài đọc kèm câu hỏi, hoặc một câu đứng riêng.
    func pages(_ picked: [Int]) -> [Page] {
        picked.sorted().filter(parts.indices.contains).flatMap { p in parts[p].groups.map { Page(part: p, group: $0) } }
    }
}

struct ExamDraft: Codable {
    var parts: [Int]
    var answers: [String: String]
    var flags: [Int]
    var left, at: Int
}

struct ExamPage: Decodable {
    let exam: Exam
    let draft: ExamDraft?
}

struct ExamResult: Decodable {
    let right, total, skipped, seconds: Int
    let parts: [Int]
    let answers: [String: String]
    let marks: [String: Bool]
}

struct ExamInfo: Decodable, Identifiable {
    struct Part: Decodable { let name: String; let minutes, count: Int }
    struct Last: Decodable { let right, total: Int; let full: Bool; let parts: [Int] }
    let id, kind, title: String
    let minutes, total: Int
    let parts: [Part]
    let last: Last?
    let draft: Bool
}

// MARK: - Danh sách đề

/// Hai hay ba nút liền nhau, nút đang chọn màu vàng.
struct Segments: View {
    let names: [String]
    @Binding var at: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(names.enumerated()), id: \.0) { i, n in
                Button { withAnimation(.snappy) { at = i } } label: {
                    Text(n).font(.system(size: 15, weight: .semibold)).foregroundStyle(i == at ? Color.ink : .cream)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background(i == at ? Color.gold : .clear, in: .capsule).contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(i == at ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color(hex: 0x14253F), in: .capsule)
        .overlay(Capsule().strokeBorder(Color(hex: 0x46638D), lineWidth: 1.5))
    }
}

/// Đề IELTS, VSTEP và TOEIC, chỉ phần Reading.
struct ExamList: View {
    @State private var exams: [ExamInfo] = []
    @State private var setup: ExamInfo?
    @State private var run: Run?

    struct Run: Identifiable {
        let id = UUID()
        let exam: String
        var parts: [Int] = []
        var review = false
    }

    private struct Reply: Decodable { let exams: [ExamInfo] }
    private let sites = [
        ("IELTS", "https://ielts.org/take-a-test/preparation-resources/sample-test-questions/academic-test"),
        ("TOEIC", "https://www.ets.org/toeic/test-takers/prepare.html"),
        ("VSTEP", "https://vstep.vnu.edu.vn/test-format/"),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ForEach(exams) { card($0) }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Các đề này do app soạn theo định dạng thi, không phải đề thi thật. Bài mẫu chính thức nằm ở trang của đơn vị tổ chức thi:")
                        .font(.system(size: 14)).foregroundStyle(Color.mist).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 10) {
                        ForEach(sites, id: \.0) { s in
                            if let u = URL(string: s.1) {
                                Link(destination: u) { Text(s.0).frame(maxWidth: .infinity) }.buttonStyle(QuietButton())
                            }
                        }
                    }
                }
                .padding(.horizontal, 4)
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .onAppear(perform: load)
        .sheet(item: $setup) { e in
            ExamSetup(exam: e) { parts in
                setup = nil
                // Đợi bảng chọn đóng hẳn rồi mới mở bài.
                Task {
                    try? await Task.sleep(for: .milliseconds(400))
                    run = Run(exam: e.id, parts: parts)
                }
            }
        }
        .fullScreenCover(item: $run, onDismiss: load) { ExamRun(id: $0.exam, parts: $0.parts, review: $0.review) }
    }

    private func load() {
        let r: Reply? = Core.call("exams")
        exams = r?.exams ?? []
    }

    private func card(_ e: ExamInfo) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "doc.text.fill").font(.system(size: 20, weight: .semibold)).foregroundStyle(Color.gold)
                    .frame(width: 48, height: 48).background(Color.chip, in: .circle)
                VStack(alignment: .leading, spacing: 3) {
                    Text(e.title).font(.system(size: 17, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                    Text("\(e.total) câu · \(e.minutes) phút · \(e.parts.count) phần").font(.system(size: 14)).foregroundStyle(Color.mist)
                }
            }
            if let l = e.last {
                Text("Lần gần nhất: đúng \(l.right) trên \(l.total) câu\(l.full ? "" : ", làm \(l.parts.count) phần")").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.good)
            }
            if e.draft {
                Button("Làm tiếp bài đang dở") { run = Run(exam: e.id) }.buttonStyle(GoldButton())
            }
            HStack(spacing: 10) {
                Button { setup = e } label: { Text(e.draft ? "Làm lại từ đầu" : "Làm bài").frame(maxWidth: .infinity) }
                if e.last != nil {
                    Button { run = Run(exam: e.id, review: true) } label: { Text("Xem lại").frame(maxWidth: .infinity) }
                }
            }
            .buttonStyle(QuietButton())
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).panel()
    }
}

/// Chọn luyện vài phần hay thi cả đề.
struct ExamSetup: View {
    let exam: ExamInfo
    let start: ([Int]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State var mode = 0
    @State private var picked: Set<Int> = [0]

    private var parts: [Int] { mode == 1 ? Array(exam.parts.indices) : picked.sorted() }
    private var minutes: Int { parts.reduce(0) { $0 + exam.parts[$1].minutes } }
    private var count: Int { parts.reduce(0) { $0 + exam.parts[$1].count } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            TopBar(title: exam.title) { dismiss() }
            Segments(names: ["Luyện theo phần", "Thi cả đề"], at: $mode)
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(Array(exam.parts.enumerated()), id: \.0) { i, p in part(i, p) }
                    if mode == 1 {
                        Text("Làm liền các phần theo đúng thời gian thi. Hết giờ app tự nộp bài.").font(.system(size: 14)).foregroundStyle(Color.mist)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
                    }
                }
            }
            .scrollIndicators(.hidden)
            Button(parts.isEmpty ? "Chọn ít nhất một phần" : "Làm \(count) câu trong \(minutes) phút") { start(parts) }
                .buttonStyle(GoldButton()).disabled(parts.isEmpty)
        }
        .padding(20)
        .foregroundStyle(Color.cream)
        .presentationDetents([.large]).presentationBackground(Color.panel)
    }

    private func part(_ i: Int, _ p: ExamInfo.Part) -> some View {
        let on = mode == 1 || picked.contains(i)
        return Button {
            if picked.contains(i) { picked.remove(i) } else { picked.insert(i) }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: on ? "checkmark.square.fill" : "square").font(.system(size: 22)).foregroundStyle(on ? Color.gold : .mist)
                VStack(alignment: .leading, spacing: 3) {
                    Text(p.name).font(.system(size: 16, weight: .semibold)).multilineTextAlignment(.leading)
                    Text("\(p.count) câu · \(p.minutes) phút").font(.system(size: 14)).foregroundStyle(Color.mist)
                }
                Spacer(minLength: 0)
            }
            .padding(16).background(Color(hex: 0x112B4B), in: .rect(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(on ? Color.gold : .line, lineWidth: 1.5)).contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(mode == 1)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Làm bài và xem lại

struct ExamRun: View {
    let id: String
    /// Trống là làm tiếp bài dở.
    var parts: [Int] = []
    @State var review = false
    /// Chỉ dùng khi chụp ảnh kiểm tra.
    var startAt = 0
    var startMap = false
    var startLow = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var exam: Exam?
    @State private var picked: [Int] = []
    @State private var pages: [Exam.Page] = []
    @State private var answers: [String: String] = [:]
    @State private var flags: Set<Int> = []
    @State private var at = 0
    @State private var target: Int?
    @State private var end = Date.distantFuture
    @State private var result: ExamResult?
    @State private var map = false
    @State private var asking = false
    /// Phần của màn hình dành cho bài đọc, kéo thanh giữa để đổi.
    @State private var split: CGFloat = 0.5
    @State private var grabbed: CGFloat?
    @FocusState private var typing: Bool

    private var questions: [ExamQuestion] { pages.flatMap(\.group.questions) }
    private var limit: Int { picked.reduce(0) { $0 + (exam?.parts[$1].minutes ?? 0) } * 60 }
    private var blank: Int { questions.filter { (answers["\($0.n)"] ?? "").isEmpty }.count }

    var body: some View {
        Group {
            if let r = result, !review {
                ExamScore(title: exam?.title ?? "", result: r, exam: exam, again: { at = 0; review = true }, close: { dismiss() })
            } else if pages.indices.contains(at) {
                paper
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.cream)
        .night()
        .onAppear(perform: open)
        .onChange(of: phase) { _, now in if now != .active { save() } }
    }

    // MARK: Mở, giữ và nộp bài

    private func open() {
        guard exam == nil, let page: ExamPage = Core.call("exam", ["id": id]) else { return }
        exam = page.exam
        if review {
            result = Core.call("exam_result", ["id": id])
            picked = result?.parts ?? []
            answers = result?.answers ?? [:]
        } else if parts.isEmpty, let d = page.draft {
            picked = d.parts
            answers = d.answers
            flags = Set(d.flags)
            at = d.at
            end = .now + Double(max(d.left, 1))
        } else {
            picked = parts
            end = .now + Double(limit)
        }
        pages = page.exam.pages(picked)
        if startAt > 0 { at = startAt }
        if !pages.indices.contains(at) { at = 0 }
        if startMap { map = true }
        if startLow { target = pages[at].group.questions.last?.n }
    }

    private func save() {
        guard !review, result == nil, exam != nil else { return }
        let d: [String: Any] = ["parts": picked, "answers": answers, "flags": Array(flags), "left": Int(end.timeIntervalSinceNow), "at": at]
        Core.run("exam_draft", ["id": id, "draft": d])
    }

    private func submit() {
        guard result == nil else { return }
        typing = false
        map = false
        asking = false
        let used = min(limit, max(0, limit - Int(end.timeIntervalSinceNow)))
        result = Core.call("exam_submit", ["id": id, "parts": picked, "answers": answers, "seconds": used])
    }

    private func go(_ page: Int) {
        guard pages.indices.contains(page) else { return }
        typing = false
        target = nil
        at = page
        save()
    }

    private func jump(_ n: Int) {
        guard let p = pages.firstIndex(where: { $0.group.questions.contains { $0.n == n } }) else { return }
        go(p)
        Task { target = n }
    }

    // MARK: Trang bài

    private var paper: some View {
        let page = pages[at]
        return VStack(spacing: 10) {
            header(page)
            if page.group.text.isEmpty {
                asks(page.group)
            } else {
                GeometryReader { g in
                    VStack(spacing: 0) {
                        // Đang gõ đáp án thì bàn phím chiếm nửa màn hình, nên bài đọc thu lại.
                        passage(page.group).frame(height: max(80, (g.size.height - 28) * (typing ? 0.4 : split)))
                        Capsule().fill(Color(hex: 0x7F90AC)).frame(width: 48, height: 5)
                            .frame(maxWidth: .infinity).frame(height: 28).contentShape(.rect)
                            .gesture(
                                DragGesture(coordinateSpace: .global)
                                    .onChanged { v in
                                        let from = grabbed ?? split
                                        grabbed = from
                                        split = min(0.8, max(0.2, from + v.translation.height / max(g.size.height, 1)))
                                    }
                                    .onEnded { _ in grabbed = nil })
                            .accessibilityLabel("Kéo để đổi cỡ bài đọc")
                        asks(page.group)
                    }
                }
            }
            if !typing { bottom }
        }
        .padding(.horizontal, 14).padding(.top, 8)
        .sheet(isPresented: $map) { sheet }
        .alert("Nộp bài?", isPresented: $asking) {
            Button("Nộp bài") { submit() }
            Button("Làm tiếp", role: .cancel) {}
        } message: {
            Text(blank == 0 ? "Bạn đã trả lời hết \(questions.count) câu." : "Còn \(blank) câu chưa trả lời.")
        }
    }

    private func header(_ page: Exam.Page) -> some View {
        let name = exam?.parts[page.part].name.split(separator: ":").first.map(String.init) ?? ""
        return HStack(spacing: 8) {
            Button {
                save()
                dismiss()
            } label: { Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44) }
                .accessibilityLabel("Thoát")
            Text(name).font(.system(size: 16, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if review {
                if let r = result { Text("Đúng \(r.right) trên \(r.total)").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.good).padding(.trailing, 8) }
            } else {
                Countdown(end: end, over: submit)
                Button { asking = true } label: {
                    Text("Nộp bài").font(.system(size: 15, weight: .bold)).foregroundStyle(Color.ink)
                        .padding(.horizontal, 14).frame(height: 44).background(Color.gold, in: .capsule)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func passage(_ g: ExamGroup) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(g.title).font(.title(22)).foregroundStyle(.white)
                ForEach(Array(g.text.enumerated()), id: \.0) { _, p in
                    if p.hasPrefix("["), p.dropFirst(2).hasPrefix("] ") {
                        Text(p.dropFirst(4)).font(.system(size: 16, weight: .bold)).foregroundStyle(Color.gold).padding(.top, 8)
                    } else {
                        Text(p).font(.system(size: 17, design: .serif)).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .modifier(Selectable(on: review))
            .frame(maxWidth: .infinity, alignment: .leading).padding(18)
        }
        .background(Color(hex: 0x0B2542).opacity(0.75), in: .rect(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color(hex: 0x46638D), lineWidth: 1.5))
        .clipShape(.rect(cornerRadius: 24))
        .id("p\(at)")
    }

    private func asks(_ g: ExamGroup) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(g.questions) { q in
                        VStack(alignment: .leading, spacing: 14) {
                            if !q.head.isEmpty { instructions(q) }
                            ask(q)
                        }
                        .id(q.n)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(18)
            }
            .scrollDismissesKeyboard(.interactively)
            .onAppear { if let t = target { Task { reader.scrollTo(t, anchor: .top) } } }
            .onChange(of: target) { _, t in if let t { withAnimation { reader.scrollTo(t, anchor: .top) } } }
        }
        .frame(maxHeight: .infinity)
        .background(Color(hex: 0x0B2542).opacity(0.62), in: .rect(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(.white.opacity(0.16), lineWidth: 1))
        .clipShape(.rect(cornerRadius: 24))
        .id("q\(at)")
    }

    private func instructions(_ q: ExamQuestion) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(q.head).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.gold).fixedSize(horizontal: false, vertical: true)
            if q.long {
                ForEach(q.options) { o in
                    Text("\(o.k). \(o.t)").font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: Một câu hỏi

    private func ask(_ q: ExamQuestion) -> some View {
        let key = "\(q.n)"
        let given = answers[key] ?? ""
        let right = result?.marks[key] ?? false
        let flagged = flags.contains(q.n)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Text("\(q.n). \(q.q)").font(.system(size: 17, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if review {
                    Image(systemName: right ? "checkmark.circle.fill" : given.isEmpty ? "minus.circle.fill" : "xmark.circle.fill")
                        .font(.system(size: 20)).foregroundStyle(right ? Color.good : given.isEmpty ? .mist : .bad)
                        .accessibilityLabel(right ? "Đúng" : given.isEmpty ? "Bỏ trống" : "Sai")
                } else {
                    Button { if flagged { flags.remove(q.n) } else { flags.insert(q.n) } } label: {
                        Image(systemName: flagged ? "flag.fill" : "flag").font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(flagged ? Color.gold : .mist).frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain).padding(.top, -10).padding(.trailing, -8)
                    .accessibilityLabel(flagged ? "Bỏ đánh dấu" : "Đánh dấu để xem lại")
                }
            }
            if q.type == "text" {
                field(q, key)
            } else if q.long {
                menu(q, key)
            } else if q.type == "pick" {
                Flow { ForEach(q.options) { chip(q, $0, key) } }
            } else {
                ForEach(q.options) { row(q, $0, key) }
            }
            if review { why(q, given, right) }
        }
    }

    /// Màu của một lựa chọn: đang chọn khi làm bài, đúng hay sai khi xem lại.
    private func paint(_ q: ExamQuestion, _ k: String, _ given: String) -> (fill: Color, edge: Color) {
        if review {
            if q.answer.contains(k) { return (Color(hex: 0x1D3D30), .good) }
            if given == k { return (Color(hex: 0x47242B), .bad) }
        } else if given == k {
            return (Color(hex: 0x3A3426), .gold)
        }
        return (Color(hex: 0x112B4B), Color(hex: 0x2F4B70))
    }

    private func row(_ q: ExamQuestion, _ o: ExamOption, _ key: String) -> some View {
        let given = answers[key] ?? ""
        let c = paint(q, o.k, given)
        let plain = given != o.k && !(review && q.answer.contains(o.k))
        let letter = plain ? Color.cream : c.edge
        return Button { answers[key] = given == o.k ? nil : o.k } label: {
            HStack(spacing: 12) {
                Text(o.k).font(.system(size: 15, weight: .bold)).foregroundStyle(letter)
                    .frame(width: 30, height: 30).overlay(Circle().strokeBorder(letter, lineWidth: 1.5))
                Text(o.t).font(.system(size: 16)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).padding(.vertical, 9).frame(maxWidth: .infinity, minHeight: 48)
            .background(c.fill, in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(c.edge, lineWidth: 1.5)).contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(review)
        .accessibilityAddTraits(given == o.k ? .isSelected : [])
    }

    private func chip(_ q: ExamQuestion, _ o: ExamOption, _ key: String) -> some View {
        let given = answers[key] ?? ""
        let c = paint(q, o.k, given)
        return Button { answers[key] = given == o.k ? nil : o.k } label: {
            Text(o.k).font(.system(size: 15, weight: .semibold)).padding(.horizontal, 14).frame(minWidth: 44).frame(height: 44)
                .background(c.fill, in: .capsule).overlay(Capsule().strokeBorder(c.edge, lineWidth: 1.5)).contentShape(.capsule)
        }
        .buttonStyle(.plain).disabled(review)
        .accessibilityAddTraits(given == o.k ? .isSelected : [])
    }

    private func menu(_ q: ExamQuestion, _ key: String) -> some View {
        let given = answers[key] ?? ""
        return Menu {
            ForEach(q.options) { o in Button("\(o.k). \(o.t)") { answers[key] = o.k } }
            if !given.isEmpty { Button("Bỏ chọn", role: .destructive) { answers[key] = nil } }
        } label: {
            HStack {
                Text(given.isEmpty ? "Chọn đáp án" : q.text(given)).font(.system(size: 16)).multilineTextAlignment(.leading)
                    .foregroundStyle(given.isEmpty ? Color.mist : .cream)
                Spacer(minLength: 0)
                if !review { Image(systemName: "chevron.up.chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.mist) }
            }
            .modifier(Box(edge: edge(q, given)))
        }
        .disabled(review)
    }

    private func field(_ q: ExamQuestion, _ key: String) -> some View {
        let given = answers[key] ?? ""
        return Group {
            if review {
                Text(given.isEmpty ? "Bỏ trống" : given).font(.system(size: 17)).foregroundStyle(given.isEmpty ? Color.mist : .cream)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField("Gõ đáp án", text: Binding { answers[key] ?? "" } set: { answers[key] = $0 })
                    .font(.system(size: 17)).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.done).focused($typing)
            }
        }
        .modifier(Box(edge: edge(q, given)))
    }

    private func edge(_ q: ExamQuestion, _ given: String) -> Color {
        if review { return result?.marks["\(q.n)"] == true ? .good : given.isEmpty ? Color(hex: 0x46638D) : .bad }
        return given.isEmpty ? Color(hex: 0x46638D) : .gold
    }

    private func why(_ q: ExamQuestion, _ given: String, _ right: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(right ? "Bạn trả lời đúng" : given.isEmpty ? "Bạn bỏ trống câu này" : "Bạn trả lời sai")
                .font(.system(size: 15, weight: .bold)).foregroundStyle(right ? Color.good : given.isEmpty ? .mist : .bad)
            if !right {
                Text("Đáp án đúng: \(q.type == "text" ? q.answer.joined(separator: " hoặc ") : q.text(q.answer[0]))").font(.system(size: 15, weight: .semibold))
            }
            Text(q.why).font(.system(size: 15)).foregroundStyle(Color.mist)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .background(Color.chip, in: .rect(cornerRadius: 16))
    }

    // MARK: Thanh dưới và danh sách câu

    private var bottom: some View {
        HStack {
            arrow("chevron.left", "Trang trước", at > 0) { go(at - 1) }
            Spacer()
            Button { map = true } label: {
                Label("\(at + 1) / \(pages.count)", systemImage: "square.grid.3x3.fill").font(.system(size: 16, weight: .semibold))
            }
            .buttonStyle(QuietButton())
            .accessibilityLabel("Danh sách câu, trang \(at + 1) trên \(pages.count)")
            Spacer()
            arrow("chevron.right", "Trang sau", at + 1 < pages.count) { go(at + 1) }
        }
        .padding(.bottom, 6)
    }

    private func arrow(_ icon: String, _ name: String, _ on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: icon).font(.system(size: 18, weight: .bold)).foregroundStyle(on ? Color.gold : Color(hex: 0x5A749C))
                .frame(width: 52, height: 48).background(Color(hex: 0x14253F), in: .capsule)
                .overlay(Capsule().strokeBorder(Color(hex: on ? 0x46638D : 0x2A3F63), lineWidth: 1.5))
        }
        .buttonStyle(.plain).disabled(!on).accessibilityLabel(name)
    }

    private var sheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Danh sách câu").font(.title(26)).foregroundStyle(.white)
                Text(review ? "Xanh là đúng, đỏ là sai, viền xám là bỏ trống." : "Nền vàng là đã trả lời, có cờ là câu bạn đánh dấu.")
                    .font(.system(size: 14)).foregroundStyle(Color.mist)
                ForEach(picked, id: \.self) { p in
                    Text(exam?.parts[p].name ?? "").font(.system(size: 15, weight: .semibold))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                        ForEach(pages.filter { $0.part == p }.flatMap(\.group.questions)) { cell($0) }
                    }
                }
            }
            .padding(24)
        }
        .foregroundStyle(Color.cream)
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible).presentationBackground(Color.panel)
    }

    private func cell(_ q: ExamQuestion) -> some View {
        let given = !(answers["\(q.n)"] ?? "").isEmpty
        let right = result?.marks["\(q.n)"] == true
        let fill = !given ? Color(hex: 0x112B4B) : !review ? .gold : right ? .good : .bad
        return Button {
            map = false
            jump(q.n)
        } label: {
            Text("\(q.n)").font(.system(size: 16, weight: .bold)).foregroundStyle(given ? Color.ink : .cream)
                .frame(maxWidth: .infinity).frame(height: 46).background(fill, in: .rect(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(given ? .clear : Color(hex: 0x46638D), lineWidth: 1.5))
                .overlay(alignment: .topTrailing) {
                    if flags.contains(q.n) { Image(systemName: "flag.fill").font(.system(size: 12)).foregroundStyle(given ? Color.ink : .gold).padding(4) }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Câu \(q.n), \(!given ? "bỏ trống" : !review ? "đã trả lời" : right ? "đúng" : "sai")")
    }
}

/// Ô chọn hay ô gõ đáp án.
private struct Box: ViewModifier {
    let edge: Color

    func body(content: Content) -> some View {
        content.padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 50)
            .background(Color(hex: 0x112B4B), in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(edge, lineWidth: 1.5))
    }
}

/// Lúc xem lại thì bôi đen được chữ trong bài để tra.
private struct Selectable: ViewModifier {
    let on: Bool

    func body(content: Content) -> some View {
        if on { content.textSelection(.enabled) } else { content.textSelection(.disabled) }
    }
}

/// Đồng hồ đếm ngược, đỏ khi còn dưới năm phút.
private struct Countdown: View {
    let end: Date
    let over: () -> Void
    @State private var left = 0
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Label(String(format: "%d:%02d", left / 60, left % 60), systemImage: "clock")
            .font(.system(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(left < 300 ? Color.bad : .cream)
            .padding(.horizontal, 12).frame(height: 44)
            .background(Color(hex: 0x14253F), in: .capsule).overlay(Capsule().strokeBorder(Color(hex: 0x46638D), lineWidth: 1.5))
            .onAppear(perform: update)
            .onChange(of: end) { _, _ in update() }
            .onReceive(tick) { _ in
                update()
                if left == 0 { over() }
            }
            .accessibilityLabel("Còn \(left / 60) phút")
    }

    private func update() { left = max(0, Int(end.timeIntervalSinceNow.rounded())) }
}

// MARK: - Kết quả

struct ExamScore: View {
    let title: String
    let result: ExamResult
    let exam: Exam?
    let again: () -> Void
    let close: () -> Void

    private var wrong: Int { result.total - result.right - result.skipped }

    var body: some View {
        VStack(spacing: 18) {
            TopBar(title: title, close: close)
            ScrollView {
                VStack(spacing: 18) {
                    Moon(happy: result.right * 2 >= result.total, size: 110).padding(.top, 8)
                    Text("Đúng \(result.right) trên \(result.total) câu").font(.title(32)).foregroundStyle(.white)
                    Text("Làm trong \(result.seconds / 60) phút \(result.seconds % 60) giây").font(.system(size: 15)).foregroundStyle(Color.mist)
                    HStack(spacing: 10) {
                        tile("Đúng", result.right, .good)
                        tile("Sai", wrong, .bad)
                        tile("Bỏ trống", result.skipped, .mist)
                    }
                    if let exam {
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(result.parts, id: \.self) { p in bar(exam, p) }
                        }
                        .padding(18).panel()
                    }
                    Text("App không quy ra điểm thi, vì mỗi đề thi thật có bảng quy đổi riêng.").font(.system(size: 14)).foregroundStyle(Color.mist)
                        .multilineTextAlignment(.center)
                }
            }
            .scrollIndicators(.hidden)
            Button("Xem lại từng câu", action: again).buttonStyle(GoldButton())
        }
        .padding(20)
    }

    private func tile(_ name: String, _ n: Int, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Text("\(n)").font(.system(size: 28, weight: .bold)).foregroundStyle(color)
            Text(name).font(.system(size: 14)).foregroundStyle(Color.mist)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 14).panel()
    }

    private func bar(_ exam: Exam, _ p: Int) -> some View {
        let all = exam.parts[p].groups.flatMap(\.questions)
        let right = all.filter { result.marks["\($0.n)"] == true }.count
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(exam.parts[p].name).font(.system(size: 15, weight: .semibold))
                Spacer()
                Text("\(right) trên \(all.count)").font(.system(size: 15)).foregroundStyle(Color.mist)
            }
            ProgressView(value: Double(right), total: Double(max(all.count, 1))).tint(.gold)
        }
    }
}

#if DEBUG
/// `exam-<màn>-<đề>-<trang>`: mở thẳng một màn hình của phần luyện đề để chụp.
struct ExamShot: View {
    let name: String
    private struct Reply: Decodable { let exams: [ExamInfo] }

    var body: some View {
        let p = name.split(separator: "-").map(String.init)
        let id = p[2]
        let at = p.count > 3 ? Int(p[3]) ?? 0 : 0
        let r: Reply? = Core.call("exams")
        let info = r?.exams.first { $0.id == id }
        switch p[1] {
        case "setup", "setupfull":
            if let info { ExamSetup(exam: info, start: { _ in }, mode: p[1] == "setup" ? 0 : 1).background(Color.panel) }
        case "result": ExamResultShot(id: id)
        case "review", "reviewwords": ExamRun(id: id, review: true, startAt: at, startLow: p[1] == "reviewwords")
        default: ExamRun(id: id, parts: Array(0..<(info?.parts.count ?? 0)), startAt: at, startMap: p[1] == "map", startLow: p[1] == "words")
        }
    }
}

private struct ExamResultShot: View {
    let id: String

    var body: some View {
        let page: ExamPage? = Core.call("exam", ["id": id])
        let r: ExamResult? = Core.call("exam_result", ["id": id])
        if let r { ExamScore(title: page?.exam.title ?? "", result: r, exam: page?.exam, again: {}, close: {}).foregroundStyle(Color.cream).night() }
    }
}
#endif
