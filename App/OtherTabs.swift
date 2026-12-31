import ActivityKit
import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var model: Model
    @State private var cards: [Card] = []
    @State private var search = ""
    @State private var rank = -1
    @State var category = ""
    @State private var adding = false

    private var shown: [Card] {
        cards.filter { c in
            (rank < 0 || c.rank == rank)
                && (category.isEmpty || c.belongs(to: category))
                && (search.isEmpty || c.text.localizedCaseInsensitiveContains(search) || c.vi.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Danh mục").font(.system(size: 16, weight: .bold))
                        Spacer()
                        Picker("Danh mục", selection: $category) {
                            Text("Tất cả danh mục").tag("")
                            ForEach(categories) { Text($0.name).tag($0.id) }
                        }
                        .tint(.gold).lineLimit(1).fixedSize()
                    }
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(-1..<rankNames.count, id: \.self) { r in
                                Button { rank = r } label: { Chip(text: r < 0 ? "Tất cả" : rankNames[r], on: rank == r) }.buttonStyle(.plain)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    Text("\(shown.count) cụm").font(.system(size: 14)).foregroundStyle(Color.mist)
                    if shown.isEmpty {
                        Text(category == "own" && rank < 0 ? "Bạn chưa thêm từ nào. Bấm dấu cộng ở trên để thêm." : "Chưa có cụm nào ở mục này.").foregroundStyle(Color.mist).multilineTextAlignment(.center).padding(.vertical, 30).frame(maxWidth: .infinity)
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(shown) { c in
                                NavigationLink(value: c) { CardRow(card: c) }.buttonStyle(.plain)
                                if c.id != shown.last?.id { Divider().overlay(Color.rule) }
                            }
                        }
                        .pane(in: RoundedRectangle(cornerRadius: 28), strength: 0.5)
                    }
                }
                .padding(20)
            }
            .foregroundStyle(Color.cream)
            .night(0.8)
            .navigationTitle("Kho cụm từ")
            .toolbarBackground(.hidden, for: .navigationBar)
            .searchable(text: $search, prompt: "Tìm cụm hoặc nghĩa")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel("Thêm từ muốn học")
                    SettingsButton()
                }
            }
            .fullScreenCover(isPresented: $adding) { AddWord() }
            .navigationDestination(for: Card.self) { CardView(card: $0) }
        }
        .onAppear { cards = model.library() }
        .onReceive(model.$today) { _ in cards = model.library() }
    }
}

/// Đổi chế độ, xem trước và bấm thử widget ngay trong app.
struct WidgetTab: View {
    @EnvironmentObject private var model: Model
    @State private var entry: Entry?
    @State private var board = Board.on

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TabHeader(title: "Widget")
                content
            }
            .foregroundStyle(Color.cream)
            .night()
            .toolbar(.hidden, for: .navigationBar)
        }
        .onAppear(perform: load)
        .onReceive(model.$today) { _ in load() }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    mode("Hiện đủ", "Luôn hiện các thông tin bạn chọn ở phần tùy chỉnh.", false)
                    mode("Kiểm tra trước", "Mỗi lần đổi cụm thì hỏi trước: khi cho cụm để chọn nghĩa tiếng Anh, khi cho nghĩa tiếng Việt để chọn cụm tiếng Anh. Đúng 3 lần liên tiếp trong ngày thì cụm mới tính là đã thuộc, cụm đến hạn thì lên mốc. Trả lời sai cụm đến hạn thì cụm lùi một mốc.", true)
                    Text("Công tắc trên widget: xanh lá là Kiểm tra trước, xám là Hiện đủ.").font(.system(size: 14)).foregroundStyle(Color.mist)
                }
                NavigationLink {
                    CustomizeView()
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "slider.horizontal.3").font(.system(size: 20, weight: .semibold)).foregroundStyle(Color.gold)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Tùy chỉnh hiển thị").font(.system(size: 17, weight: .bold))
                            Text("Chọn thông tin, thời gian đổi cụm, chữ in hoa.").font(.system(size: 14)).foregroundStyle(Color.mist)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mist)
                    }
                    .padding(16).panel().contentShape(.rect)
                }
                .buttonStyle(.plain)
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(isOn: $board) { Text("Khung to ở Màn hình khóa").font(.system(size: 17, weight: .bold)) }
                    Text("Khung và widget hiện cùng một cụm. Khi đang bật hỏi, khung hiện câu hỏi với bốn đáp án. Nếu máy còn khóa, iPhone bắt mở khóa rồi mới nhận đáp án; muốn trả lời mà không mở khóa thì dùng Hỏi bằng thông báo. iOS không cho khung tự đổi đều, nên khi bật khung, cả hai đứng ở một cụm lâu hơn. Bấm Tiếp hoặc mở app để đổi cụm, nút Tiếp cũng cần mở khóa máy. Tắt khung thì widget lại tự đổi đều. iOS tắt khung sau 8 giờ, mở app là khung hiện lại.")
                        .font(.system(size: 14)).foregroundStyle(Color.mist)
                    if board, !Board.allowed {
                        Text("Hãy bật Hoạt động trực tiếp cho app Sumhy trong Cài đặt của iPhone.")
                            .font(.system(size: 14)).foregroundStyle(Color.bad)
                    }
                }
                .padding(16).panel()
                .onChange(of: board) { _, now in
                    Board.on = now
                    Task { await Board.refresh(start: true) }
                }
                QuizPanel(asking: model.today.quizMode)
                if let entry {
                    label("Màn hình khóa, khung to")
                    HomeCard(entry: entry, compact: true, board: true)
                        .padding(.horizontal, 12).padding(.vertical, 10).frame(height: 160)
                        .background { BoardSky() }
                        .clipShape(.rect(cornerRadius: 24)).padding(.horizontal, -12)
                        .environment(\.colorScheme, .dark)
                    label("Màn hình chính, cỡ lớn")
                    HomeFrame(entry: entry).padding(.horizontal, -12)
                    label("Màn hình khóa, ô nhỏ dưới đồng hồ")
                    HStack(spacing: 14) {
                        LockCard(entry: entry).frame(width: 172, height: 76)
                        RoundSwitch(quiz: model.today.quizMode).frame(width: 72, height: 72)
                    }
                    .foregroundStyle(.white)
                    .padding(18).frame(maxWidth: .infinity)
                    .background(Color.deep, in: .rect(cornerRadius: 24))
                    Text("Bấm được ngay ở đây để thử. Bấm ở đây tính như bấm trên widget thật.")
                        .font(.system(size: 14)).foregroundStyle(Color.mist)
                }
                steps("Tự hiện khung to mỗi sáng", [
                    "Mở app Phím tắt, chọn Tự động hóa, chạm dấu cộng.",
                    "Chọn Thời gian trong ngày, đặt giờ, lặp hằng ngày, chọn Chạy ngay lập tức.",
                    "Tìm Sumhy, chọn Hiện khung từ vựng ở Màn hình khóa.",
                ])
                steps("Thêm ô nhỏ vào Màn hình khóa", [
                    "Nhấn giữ Màn hình khóa, chọn Tùy chỉnh, rồi chọn Màn hình khóa.",
                    "Chạm vào ô widget dưới đồng hồ, tìm Sumhy.",
                    "Thêm widget chữ nhật. Muốn có công tắc thì thêm cả widget tròn.",
                    "Khi máy đang khóa, nút chỉ chạy sau khi mở khóa bằng Face ID hoặc mật mã.",
                ])
                steps("Thêm vào Màn hình chính", [
                    "Nhấn giữ chỗ trống trên Màn hình chính, chạm Sửa, rồi Thêm tiện ích.",
                    "Tìm Sumhy, chọn cỡ vừa hoặc cỡ lớn rồi chạm Thêm tiện ích. Cả hai rộng hết hàng.",
                ])
            }
            .padding(20)
        }
    }

    private func load() {
        let t: Timetable? = Core.call("timeline", ["count": 1])
        entry = t?.entries.first
    }

    private func label(_ s: String) -> some View {
        Text(s).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mist)
    }

    private func mode(_ name: String, _ text: String, _ quiz: Bool) -> some View {
        let on = model.today.quizMode == quiz
        return Button { model.change("mode", ["quiz": quiz]) } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).font(.system(size: 17, weight: .bold))
                    Text(text).font(.system(size: 14)).foregroundStyle(Color.mist).multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 22)).foregroundStyle(on ? Color.gold : .mist)
            }
            .padding(16)
            .contentShape(.rect)
            .glass(in: RoundedRectangle(cornerRadius: 28), edge: on ? .gold : nil)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func steps(_ name: String, _ list: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(name).font(.system(size: 17, weight: .bold))
            ForEach(Array(list.enumerated()), id: \.0) { i, s in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(i + 1)").font(.system(size: 15, weight: .bold)).foregroundStyle(Color.gold)
                    Text(s).font(.system(size: 15))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(18).panel()
    }
}

struct SettingsView: View {
    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    /// Cuộn sẵn tới mục Tài khoản, chỉ dùng khi chụp ảnh kiểm tra.
    var atAccount = false
    @State private var profile = false
    @State private var confirmReset = false
    /// Đang lưu một bản lên tài khoản trước khi xóa.
    @State private var wiping = false
    /// Lý do chưa lưu được bản đó. Có chữ là đang hỏi có xóa tiếp không.
    @State private var unsaved = ""
    @State private var measuring = false
    @State private var hasKey = AI.ready
    @ObservedObject private var painter = Painter.shared
    @State private var voice = VoiceKind.chosen
    @ObservedObject private var cloud = Cloud.shared
    private static let accountID = "tai-khoan"
    private static let sample = "Good things take time, so keep going."

    private var version: String {
        let i = Bundle.main.infoDictionary ?? [:]
        return "\(i["CFBundleShortVersionString"] ?? "") (\(i["CFBundleVersion"] ?? ""))"
    }

    private var goal: Binding<Int> {
        Binding { model.today.goalChosen ? model.today.goal : 0 } set: { if $0 > 0 { model.change("goal", ["n": $0]) } }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                form.onAppear {
                    hasKey = AI.ready
                    voice = .chosen
                    if atAccount { Task { reader.scrollTo(Self.accountID, anchor: .center) } }
                }
            }
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 48)
            .night()
            .navigationTitle("Cài đặt")
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar { Button("Đóng") { dismiss() } }
        }
        .sheet(isPresented: $profile) { Onboarding() }
        .fullScreenCover(isPresented: $measuring, onDismiss: model.reload) { VocabTestView(stage: model.today.vocab == nil ? .intro : .result) }
        .confirmationDialog(cloud.account == nil ? "Xóa hết tiến độ học? Chỉ lấy lại được nếu bạn đã lưu ra tệp." : "Xóa hết tiến độ học trên mọi máy của tài khoản này? App sẽ lưu một bản lên tài khoản trước khi xóa.", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Xóa hết", role: .destructive, action: wipe)
        }
        .confirmationDialog("Chưa có bản sao lưu trên tài khoản", isPresented: Binding { !unsaved.isEmpty } set: { if !$0 { unsaved = "" } }, titleVisibility: .visible) {
            Button("Vẫn xóa hết", role: .destructive) { model.change("reset") }
            Button("Thôi, giữ lại", role: .cancel) {}
        } message: {
            Text("\(unsaved) Nếu vẫn xóa, có thể bạn không lấy lại được phần học gần đây.")
        }
    }

    /// Đang đăng nhập thì lưu một bản lên tài khoản trước, không lưu được thì hỏi lại.
    private func wipe() {
        guard cloud.account != nil else {
            model.change("reset")
            return
        }
        wiping = true
        Task {
            let problem = await cloud.backUp(.reset)
            // Mất mạng thì có lỗi ngay, phải đợi hộp trước đóng hẳn mới mở được hộp hỏi lại.
            if problem != nil { try? await Task.sleep(for: .milliseconds(600)) }
            wiping = false
            if let problem { unsaved = problem } else { model.change("reset") }
        }
    }

    private var form: some View {
        Form {
            Group {
                Section {
                    NavigationLink { KeyView() } label: { LabeledContent { Text(hasKey ? "Đã có" : "Chưa có") } label: { Label("Khóa AI miễn phí", systemImage: "key.fill") } }
                    NavigationLink { PainterKeyView() } label: { LabeledContent { Text(painter.ready ? "Đã bật" : "Chưa bật") } label: { Label("Tự vẽ hình cho từ mới", systemImage: "photo") } }
                } header: {
                    Text("Viết từ mới và chấm câu").foregroundStyle(Color.mist)
                } footer: {
                    Text("Bấm vào để xem 3 bước lấy khóa. Khóa do bạn tự lấy ở Google, không mất tiền. Không có khóa thì app vẫn học, đọc và chấm phát âm bình thường.").foregroundStyle(Color.mist)
                }
                Section {
                    AppearancePicker()
                } header: {
                    Text("Giao diện").foregroundStyle(Color.mist)
                } footer: {
                    Text("Hệ thống là đổi theo cài đặt Sáng, Tối của iPhone. Widget ở Màn hình chính cũng đổi theo lựa chọn này.").foregroundStyle(Color.mist)
                }
                Section {
                    Picker("Mục tiêu hôm nay", selection: goal) {
                        if !model.today.goalChosen { Text("Chưa chọn").tag(0) }
                        ForEach(Set(goals + [model.today.goal]).sorted(), id: \.self) { Text("\($0) cụm").tag($0) }
                    }
                    Button("Đổi trình độ và chủ đề") { profile = true }
                    LabeledContent("Trình độ", value: model.today.level)
                    LabeledContent("Chủ đề đang học", value: "\(model.today.topics.count)")
                } header: {
                    Text("Học").foregroundStyle(Color.mist)
                }
                Section {
                    Button { measuring = true } label: {
                        LabeledContent(model.today.vocab == nil ? "Đo vốn từ" : "Xem kết quả hoặc đo lại", value: model.today.vocab?.text ?? "Chưa đo")
                    }
                } header: {
                    Text("Vốn từ").foregroundStyle(Color.mist)
                } footer: {
                    Text("Con số là ước lượng. Nên đo lại sau vài tháng để thấy tiến bộ.").foregroundStyle(Color.mist)
                }
                Section {
                    Picker("Giọng", selection: $voice) { ForEach(VoiceKind.allCases) { Text($0.name).tag($0) } }
                        .onChange(of: voice) { _, now in
                            VoiceKind.chosen = now
                            Voice.say(Self.sample)
                        }
                    Button("Nghe thử") { Voice.say(Self.sample) }
                } header: {
                    Text("Giọng đọc mẫu").foregroundStyle(Color.mist)
                } footer: {
                    Text("Giọng Kokoro nằm sẵn trong app, miễn phí và không cần mạng. Câu nào nghe lần đầu có thể phải đợi một chút, lần sau nghe ngay.").foregroundStyle(Color.mist)
                }
                Section {
                    LabeledContent("Cách chấm", value: "Ngay trên iPhone")
                } header: {
                    Text("Chấm phát âm").foregroundStyle(Color.mist)
                } footer: {
                    Text("Không cần mạng hay khóa. Bản ghi không rời iPhone và bị xóa sau khi chấm.").foregroundStyle(Color.mist)
                }
                Section {
                    LabeledContent("Phiên bản Sumhy", value: version)
                    LabeledContent("App và widget chung dữ liệu", value: SharedFolder.place.group == nil ? "Không" : "Có")
                    if let g = SharedFolder.place.group { Text(g).font(.footnote).foregroundStyle(.secondary) }
                } header: {
                    Text("Kiểm tra máy").foregroundStyle(Color.mist)
                } footer: {
                    Text("Nếu ghi Không, widget sẽ không thấy mục tiêu và cụm bạn đã học trong app.").foregroundStyle(Color.mist)
                }
                if cloud.available {
                    Section {
                        NavigationLink { AccountView() } label: {
                            LabeledContent { Text(cloud.account == nil ? "Cần đăng nhập lại" : "Đang bật") } label: { Label("Tài khoản", systemImage: "arrow.triangle.2.circlepath") }
                        }
                        .id(Self.accountID)
                    } header: {
                        Text("Học trên nhiều máy").foregroundStyle(Color.mist)
                    } footer: {
                        Text("Các máy đăng nhập cùng tài khoản thì dùng chung tiến độ. Mất mạng vẫn học được bình thường.").foregroundStyle(Color.mist)
                    }
                }
                Section {
                    NavigationLink("Sao lưu và khôi phục") { BackupView() }
                    Button(wiping ? "Đang sao lưu trước khi xóa..." : "Xóa hết tiến độ", role: .destructive) { confirmReset = true }.disabled(wiping)
                } header: {
                    Text("Dữ liệu học").foregroundStyle(Color.mist)
                } footer: {
                    Text("Khi xóa, từ bạn tự thêm vẫn được giữ. Đang đăng nhập thì app lưu một bản lên tài khoản trước, và bạn khôi phục được trong mục Sao lưu và khôi phục.").foregroundStyle(Color.mist)
                }
                Section {
                    Text("IPA lấy từ CMU Pronouncing Dictionary, © Carnegie Mellon University. Chấm phát âm dùng model wav2vec2-base-phones-en của OpenPronounce (giấy phép AGPL-3.0), chạy bằng ONNX Runtime của Microsoft (MIT). Giọng đọc mẫu là Kokoro-82M của hexgrad (Apache-2.0). Thang điểm học từ bộ dữ liệu speechocean762 (CC BY 4.0). Độ khó của từ đối chiếu với CEFR-J Wordlist 1.5 (Yukio Tono, Tokyo University of Foreign Studies) và Octanove Vocabulary Profile C1/C2 (CC BY-SA 4.0). Từ TOEIC, từ nền thông dụng và từ học thuật chọn theo TOEIC Service List 1.2, New General Service List 1.2 và New Academic Word List 1.2 (Browne, Culligan, Phillips, CC BY-SA 4.0). Từ khó của IELTS, TOEIC và VSTEP chọn bằng cách đếm từ trong bài mẫu các đơn vị tổ chức thi công bố, đối chiếu với bảng mức độ người học biết từ của Brysbaert, Keuleers và Mandera (Đại học Ghent, CC BY-NC-SA 4.0). Đề luyện Reading do app soạn theo định dạng thi, không phải đề thi thật. Bài đo vốn từ lấy từ theo hạng tần suất của New General Service List, nghĩa do AI viết. Từ vựng cho trẻ tham khảo danh sách từ Pre A1 Starters, A1 Movers, A2 Flyers của Cambridge English. Thuật ngữ chuyên ngành đối chiếu với APA Dictionary of Psychology, từ điển của Viện Ung thư Quốc gia Mỹ (NCI), bảng thuật ngữ của NIST và Scrum Guide ở những mục tra được. Định nghĩa, câu ví dụ và bài đọc do AI viết, chưa có chuyên gia kiểm. Nghĩa tra trên mạng khi chưa có khóa AI lấy từ Wiktionary qua freedictionaryapi.com (CC BY-SA 4.0). Phần viết từ mới, chấm câu và soạn bài dùng Gemini của Google.")
                        .font(.footnote).foregroundStyle(Color.mist)
                } header: {
                    Text("Nguồn").foregroundStyle(Color.mist)
                }
            }
            .listRowBackground(Color.frost.opacity(0.5))
        }
    }
}

#if DEBUG
/// Google giả để thử cả đường đi: lần đầu từ chối khuôn dữ liệu, lần hai trả lời trong khung mã và có một câu ví dụ hỏng.
final class FakeAI: URLProtocol {
    private static var calls = 0

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host() == "generativelanguage.googleapis.com" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        Self.calls += 1
        let refused = Shots.name == "add-refused"
        let talking = Shots.name == "talk-run"
        let status = refused ? 403 : Self.calls == 1 ? 400 : 200
        let entry = """
        {"valid": true, "text": "self-deprecating", "kind": "a", "vi": "hay tự chê mình cho vui", "en": "joking about your own faults",
         "hint": "Dùng khi ai đó đem tật xấu của mình ra đùa.",
         "examples": [{"en": "His self-deprecating jokes made everyone like him.", "vi": "Mấy câu tự chê mình của anh ấy làm ai cũng quý."},
          {"en": "The sky is very dark tonight.", "vi": "Câu hỏng, không có cụm."},
          {"en": "She gave a short, self-deprecating speech.", "vi": "Cô ấy nói vài lời ngắn, tự đùa về mình."}],
         "sounds": [{"word": "deprecating", "phones": "D EH1 P R AH0 K EY2 T IH0 NG"}]}
        """
        let body: [String: Any] = status == 200
            ? ["candidates": [["content": ["parts": [["text": "```json\n\(talking ? TalkShot.reply : entry)\n```"]]]]]]
            : ["error": ["code": status, "status": refused ? "PERMISSION_DENIED" : "INVALID_ARGUMENT", "message": "thử"]]
        guard let url = request.url, let r = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: r, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: (try? JSONSerialization.data(withJSONObject: body)) ?? Data())
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// Từng bước của phần luyện nói, đứng yên để chụp.
struct TalkShot: View {
    let name: String
    @State private var talk: Talk?

    static let reply = """
    {"ok": true, "title": "Đi cà phê với bạn", "partner": "bạn thân", "sounds": [], "lines": [
     {"me": false, "en": "Hey! Do you want to get a coffee?", "vi": "Này, đi uống cà phê không?"},
     {"me": true, "en": "Sure! I know a nice place near here.", "vi": "Được chứ! Mình biết một quán hay gần đây."},
     {"me": false, "en": "Great. What do you usually drink?", "vi": "Hay quá. Bạn hay uống gì?"},
     {"me": true, "en": "I usually get an iced coffee with milk.", "vi": "Mình hay gọi cà phê sữa đá."},
     {"me": false, "en": "Sounds good. Is it very sweet?", "vi": "Nghe ngon đấy. Có ngọt lắm không?"},
     {"me": true, "en": "A little, so I ask for less sugar.", "vi": "Hơi hơi, nên mình xin ít đường."},
     {"me": false, "en": "Nice. Should we go now?", "vi": "Hay đấy. Mình đi luôn nhé?"},
     {"me": true, "en": "Yes, let's go. It's on me today!", "vi": "Ừ, đi thôi. Hôm nay mình trả!"}]}
    """

    private struct Sample: Decodable { let title, partner: String; let lines: [Talk.Line] }

    var body: some View {
        Group {
            if name == "talk-offline" {
                TalkHome(topic: "Rủ bạn đi cà phê sau giờ làm", problem: "Không kết nối được. Bạn kiểm tra mạng rồi thử lại nhé.")
            } else if let talk {
                if name == "talk-preview" || name == "talk-run" { TalkCover(talk: talk) } else { TalkView(run: posed(talk), still: true) {} }
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.cream)
        .talkSky()
        .task {
            // "talk-run" đi qua đúng đường soạn bài, với câu trả lời giả của AI.
            if name == "talk-run" {
                talk = try? await TalkWriter.write("đi cà phê")
            } else if let s = try? JSONDecoder().decode(Sample.self, from: Data(Self.reply.utf8)) {
                talk = Talk(id: "ai-mau", icon: "cup.and.saucer.fill", title: s.title, partner: s.partner, lines: s.lines)
            }
        }
    }

    private func posed(_ talk: Talk) -> TalkRun {
        let run = TalkRun(talk)
        let first = TalkRun.Result(id: 1, text: talk.lines[1].en, score: 91, tries: 1)
        let second = TalkRun.Result(id: 3, text: talk.lines[3].en, score: 86, tries: 3)
        switch name {
        case "talk-model": run.pose(.model, at: 3, results: [first])
        case "talk-listen": run.pose(.listening, at: 3, results: [first])
        case "talk-hidden": run.pose(.model, at: 3, results: [first], hidden: true)
        case "talk-fix": run.pose(.fix, at: 3, score: Self.weak(talk.lines[3].en), tries: 2, results: [first])
        case "talk-melody": run.pose(.fix, at: 3, score: Self.even(talk.lines[3].en), tries: 2, results: [first])
        case "talk-tips": run.pose(.passed, at: 3, score: Self.rising, tries: 1, results: [first, second])
        case "talk-fix-skip": run.pose(.fix, at: 3, score: Self.weak(talk.lines[3].en), tries: 3, results: [first])
        case "talk-reply": run.pose(.partner, at: 4, results: [first, second])
        default:
            run.pose(.finished, at: 7, results: [first, second, .init(id: 5, text: talk.lines[5].en, score: nil, tries: 3), .init(id: 7, text: talk.lines[7].en, score: 88, tries: 1)])
        }
        return run
    }

    private static func weak(_ text: String) -> Pronunciation {
        let words = text.split(separator: " ").map { w in
            let n = w == "usually" ? 22 : w == "iced" ? 64 : 92
            return Pronunciation.Word(text: String(w), score: n, missed: false, parts: [.init(text: String(w), score: n)], sounds: [])
        }
        return Pronunciation(ok: false, score: 68, words: words, problem: "", fixes: [
            .init(word: "usually", ipa: "ʒ", score: 22, tip: "Rung cổ họng, môi hơi tròn, giữ hơi dài một chút.", said: "Bạn đọc thành /z/."),
            .init(word: "iced", ipa: "t", score: 64, tip: "Đừng bỏ âm cuối. Chạm lưỡi sau răng trên rồi bật nhẹ “t”.", said: "Bạn bỏ mất âm cuối."),
        ], melody: steady)
    }

    /// Đọc các từ đều nhau.
    private static let steady = Pronunciation.Melody(note: "Nhịp câu còn khác giọng mẫu", beats: MelodyShot.beats([
        ("I", 0, false, 48, 40, false), ("u", 1, true, 50, 78, false), ("sual", 1, false, 48, 50, false), ("ly", 1, false, 48, 44, false),
        ("get", 2, false, 48, 46, false), ("an", 3, false, 48, 26, false), ("iced", 4, true, 62, 62, false), ("cof", 5, true, 54, 96, true),
        ("fee", 5, false, 48, 38, false), ("with", 6, false, 50, 18, true), ("milk", 7, true, 48, 34, false),
    ]), tips: [
        .init(kind: "push", title: "Nhấn mạnh “coffee”", text: "Từ này mang ý chính. Đọc to hơn, dài hơn các từ quanh nó."),
        .init(kind: "light", title: "Đọc lướt “with”", text: "Từ nối thì đọc nhanh và nhẹ, gần như dính vào từ sau."),
    ])

    /// Chỉ còn góp ý nhấn nhá, không có âm sai.
    private static func even(_ text: String) -> Pronunciation {
        var p = weak(text)
        p.fixes = []
        return p
    }

    /// Câu dài đã đạt mà cuối câu còn lên giọng.
    private static let rising = Pronunciation(
        ok: true, score: 88,
        words: "We had to put off the picnic because of the rain.".split(separator: " ").map {
            .init(text: String($0), score: 92, missed: false, parts: [.init(text: String($0), score: 92)], sounds: [])
        },
        problem: "", fixes: [],
        melody: .init(note: "Cuối câu đang lên giọng", beats: MelodyShot.beats([
            ("We", 0, false, 40, 40, false), ("had", 1, false, 44, 42, false), ("to", 2, false, 36, 34, false), ("put", 3, true, 60, 62, false),
            ("off", 4, true, 76, 74, false), ("the", 5, false, 42, 44, false), ("pic", 6, true, 50, 84, false), ("nic", 6, false, 46, 46, false),
            ("be", 7, false, 40, 42, false), ("cause", 7, false, 48, 50, false), ("of", 8, false, 38, 38, false), ("the", 9, false, 34, 30, false),
            ("rain", 10, true, 78, 24, true),
        ]), tips: [.init(kind: "ending", title: "Xuống giọng ở cuối câu", text: "Câu kể thì hạ giọng ở “rain”. Lên giọng nghe như đang hỏi.")]))
}

/// Đường giọng mẫu để chụp ảnh.
private enum MelodyShot {
    static func beats(_ list: [(String, Int, Bool, Int, Int, Bool)]) -> [Pronunciation.Melody.Beat] {
        list.map { .init(text: $0.0, word: $0.1, strong: $0.2, you: $0.3, sample: $0.4, off: $0.5) }
    }

    static let conclusion = Pronunciation.Melody(note: "Trọng âm của “conclusion” nằm ở âm thứ hai", beats: beats([
        ("draw", 0, true, 60, 62, false), ("a", 1, false, 34, 36, false), ("con", 2, false, 92, 34, true), ("clu", 2, true, 46, 90, true), ("sion", 2, false, 30, 24, false),
    ]), tips: [.init(kind: "stress", title: "con-CLU-sion", text: "Đọc “clu” to và dài hơn, “con” và “sion” đọc nhẹ.")])
}

/// Từng bước của thử thách phát âm, đứng yên để chụp.
struct ChallengeShot: View {
    let name: String

    var body: some View { ChallengeView(run: posed(), still: true) {} }

    private func posed() -> ChallengeRun {
        let run = ChallengeRun()
        let draw = ChallengeItem(id: "v41", text: "draw a conclusion", vi: "Rút ra kết luận", ipa: "drɔ ə kənˈkluʒən", sentence: 0)
        let reach = ChallengeItem(id: "k29", text: "reach a compromise", vi: "Đạt được thỏa hiệp", ipa: "ritʃ ə ˈkɑmprəˌmaɪz", sentence: 0)
        let jump = ChallengeItem(id: "h183", text: "Don't jump to conclusions; maybe he is late because of the traffic.",
                                 vi: "Đừng kết luận vội vàng; có thể anh ấy đến muộn vì kẹt xe.", ipa: "", sentence: 1)
        let z = Pronunciation.Fix(word: "compromise", ipa: "z", score: 22, tip: "Đừng bỏ âm cuối. Kéo hơi như “xì” nhưng cổ họng rung.", said: "Bạn đọc thành /s/.")
        let ch = Pronunciation.Fix(word: "reach", ipa: "tʃ", score: 64, tip: "Chạm lưỡi rồi bật mạnh như “ch” kèm hơi gió ở cuối từ.")
        let zh = Pronunciation.Fix(word: "conclusions", ipa: "ʒ", score: 22, tip: "Chu môi, đẩy hơi như “suỵt” nhưng cổ họng rung.")
        let k = Pronunciation.Fix(word: "traffic", ipa: "k", score: 64, tip: "Đừng bỏ âm cuối. Bật nhẹ hơi “k” ở cuống lưỡi.")
        func save(_ streak: Int, spare: Bool = true) -> ChallengeSave { ChallengeSave(streak: streak, best: max(12, streak), before: 12, spare: spare) }
        switch name {
        case "dare-first": run.pose(.intro, ChallengeSave(), item: draw)
        case "dare-intro": run.pose(.intro, save(7), item: draw)
        case "dare-ready": run.pose(.ready, save(7, spare: false), item: draw)
        case "dare-listen": run.pose(.listening, save(7), item: draw)
        case "dare-pass": run.pose(.passed, save(8), item: draw, score: Self.marked(draw.text, 92, []))
        case "dare-tips":
            var p = Self.marked(draw.text, 86, [])
            p.melody = MelodyShot.conclusion
            run.pose(.passed, save(8), item: draw, score: p)
        case "dare-retry": run.pose(.retry, save(8, spare: false), item: reach, score: Self.marked(reach.text, 64, [z, ch]))
        case "dare-stage": run.pose(.stage, save(10), item: draw)
        case "dare-sentence": run.pose(.ready, save(12), item: jump)
        case "dare-unheard": run.pose(.ready, save(7), item: draw, problem: "Không nghe rõ tiếng bạn. Hãy đọc to hơn, gần micrô hơn.")
        case "dare-over": run.pose(.over, save(0), item: reach, score: Self.marked(reach.text, 64, [z, ch]), ending: .init(streak: 8, before: 12))
        default: run.pose(.over, save(0), item: jump, score: Self.marked(jump.text, 71, [zh, k]), ending: .init(streak: 13, before: 12))
        }
        return run
    }

    private static func marked(_ text: String, _ score: Int, _ fixes: [Pronunciation.Fix]) -> Pronunciation {
        let words = text.split(separator: " ").map { w in
            let n = fixes.first { w.hasPrefix($0.word) }?.score ?? 92
            return Pronunciation.Word(text: String(w), score: n, missed: false, parts: [.init(text: String(w), score: n)], sounds: [])
        }
        return Pronunciation(ok: score >= 80, score: score, words: words, problem: "", fixes: fixes)
    }
}

/// Mở thẳng một màn hình để máy build chụp ảnh kiểm tra.
enum Shots {
    static var name: String? {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-shot"), i + 1 < a.count else { return nil }
        return a[i + 1]
    }

    @MainActor @ViewBuilder
    static func view(_ name: String, model: Model) -> some View {
        switch name {
        case "level": Onboarding()
        case "topic": Onboarding(page: 1)
        case let p where p.hasPrefix("setup-"): PathSetup(page: Int(p.suffix(1)) ?? 0, purpose: .ielts, hasExam: true)
        case "path": PathView()
        case "path-fresh": PathView(fresh: true)
        case "backup": NavigationStack { BackupView() }
        case let a where a.hasPrefix("account"): NavigationStack { AccountView(proving: a == "account-delete") }.onAppear { Cloud.shared.pose(String(a.dropFirst(8))) }
        case let b where b.hasPrefix("backup-"):
            NavigationStack { BackupView(picked: b == "backup-ask" ? SavedCopy(slot: .manual, at: .now) : nil) }.onAppear { Cloud.shared.pose(String(b.dropFirst(7))) }
        case "gate": Gate()
        case let s where s.hasPrefix("signin"): SignInView(creating: false, email: s == "signin" ? "" : "nguoihoc@example.com").onAppear { Cloud.shared.pose(String(s.dropFirst(7))) }
        case let s where s.hasPrefix("signup"): SignInView(creating: true, email: s == "signup" ? "" : "nguoihoc@example.com").onAppear { Cloud.shared.pose(String(s.dropFirst(7))) }
        case "today": Tabs()
        case let f where f.hasPrefix("flash"): FlashShot(name: f)
        case "today-expired": Tabs().onAppear { Cloud.shared.pose("expired") }
        case "today-goal": Tabs(repick: true)
        case let r where r.hasPrefix("round-"): RoundShot(name: r)
        case let f where f.hasPrefix("fitr-"): if let c = model.card(String(f.dropFirst(5))) { ReverseGallery(card: c) }
        case let f where f.hasPrefix("sentence-"): if let c = model.card(String(f.dropFirst(9))) { LessonView(cards: [c], pose: .init(step: "speak", sentence: true)) }
        case let f where f.hasPrefix("scoreds-"): if let c = model.card(String(f.dropFirst(8))) { LessonView(cards: [c], pose: .init(step: "speak", sample: true, sentence: true)) }
        case "library": Tabs(tab: 1)
        case "library-psy": LibraryView(category: "psy")
        case "widget": Tabs(tab: 2)
        case "hoi":
            VStack(spacing: 18) {
                QuizPanel(asking: true, on: true)
                QuizPanel(asking: false)
            }
            .padding(20).frame(maxHeight: .infinity).foregroundStyle(Color.cream).night()
        case "settings": Tabs().onAppear { model.settings = true }
        case "settings-account": SettingsView(atAccount: true).onAppear { Cloud.shared.pose("in") }
        case "held": HeldShot()
        case "customize": NavigationStack { CustomizeView() }
        case "customize-lock": NavigationStack { CustomizeView(onLock: true) }
        case "card": LessonView(cards: Array(model.today.new.prefix(3)))
        case "speak": if let c = model.today.new.first { LessonView(cards: [c], pose: .init(step: "speak")) }
        case let f where f.hasPrefix("speak-"): if let c = model.card(String(f.dropFirst(6))) { LessonView(cards: [c], pose: .init(step: "speak")) }
        case "scored": if let c = model.card("v41") { LessonView(cards: [c], pose: .init(step: "speak", sample: true)) }
        case "result": LessonView(cards: Array(model.library().filter { ["v02", "l24", "t009"].contains($0.id) }), pose: .init(result: true))
        case "milestone": ReviewView(still: true)
        case "milestone-end": ReviewView(ended: Array(model.today.due.prefix(5)), missed: Set(model.today.due.prefix(1).map(\.id)))
        case let f where f.hasPrefix("fit-"): if let c = model.card(String(f.dropFirst(4))) { FitGallery(card: c) }
        case let f where f.hasPrefix("card-"): if let c = model.card(String(f.dropFirst(5))) { LessonView(cards: [c]) }
        case let f where f.hasPrefix("scored-"): if let c = model.card(String(f.dropFirst(7))) { LessonView(cards: [c], pose: .init(step: "speak", sample: true)) }
        case "reading": ReadingView()
        case "reading-quiz": ReadingView(atQuiz: true)
        case "reading-phrase": ReadingView(tap: "phrase")
        case let r where r.hasPrefix("reading-word-"): ReadingView(tap: String(r.dropFirst(13)))
        case "add": AddWord(text: "go stargazing")
        case "add-nokey": AddWord(text: "go stargazing")
        case "add-draft": AddWord(draft: sampleDraft)
        case "add-form": AddWord(draft: sampleDraft, form: true)
        case "add-run": AddWord(text: "self-deprecating", auto: true)
        case "add-refused": AddWord(text: "put up", auto: true)
        case "library-own": NavigationStack { LibraryView(category: "own") }
        case "own": if let c = model.today.new.first(where: { $0.topic == "own" }) { NavigationStack { CardView(card: c) } }
        case "key": NavigationStack { KeyView() }
        case "paint-key": NavigationStack { PainterKeyView() }
        case "write-good": if let c = model.card("v02") { SentenceView(card: c, text: "I put off my homework because I was tired.", verdict: good) }
        case "write-bad": if let c = model.card("v02") { SentenceView(card: c, text: "Yesterday I put off to call my mother.", verdict: bad) }
        case "write-nokey": if let c = model.card("v02") { SentenceView(card: c) }
        case "vocab": VocabTestView()
        case "vocab-ask": VocabTestView(stage: .asking, at: 20)
        case "vocab-result": VocabTestView(stage: .result)
        case "vocab-unsure": VocabTestView(stage: .unsure, missed: missedWords)
        case "vocab-missed": MissedWords(list: missedWords).padding(20).foregroundStyle(Color.cream).frame(maxHeight: .infinity).night()
        case "library-core": LibraryView(category: "core")
        case "wide": WidthGallery(ids: ["v02", "v67", "t110", "m01"])
        case "wide-ask": WidthGallery(ids: ["v02", "x056", "t110", "m01"], kind: "ask")
        case "wide-plain": WidthGallery(ids: ["v02", "v67", "t110", "m01"], look: Look())
        case "wide-result": WidthGallery(ids: ["v02", "v67", "t110", "m01"], kind: "result")
        case "gallery": WidgetGallery()
        case "practice": Tabs(tab: 3)
        case "exams": Tabs(tab: 3, part: 1)
        case "talk", "talk-nokey": Tabs(tab: 3, part: 2)
        case let t where t.hasPrefix("talk-"): TalkShot(name: t)
        case let c where c.hasPrefix("dare-"): ChallengeShot(name: c)
        case let e where e.hasPrefix("exam-"): ExamShot(name: e)
        case "quiz-pass": QuizView(level: 1, results: Array(repeating: true, count: 9) + [false])
        case "quiz-fail": QuizView(level: 1, results: [true, false, true, false, false, true, true, true, false, true])
        case let q where q.hasPrefix("quiz-"): QuizShot(name: q)
        default: Tabs()
        }
    }

    private static let good = Verdict(usesPhrase: true, grammar: true, context: true, corrected: "", comment: "Câu tự nhiên, bạn dùng đúng “put off” với một việc cụ thể.", suggestion: "She keeps putting off her visit to the dentist.")
    private static let bad = Verdict(usesPhrase: true, grammar: false, context: true, corrected: "Yesterday I put off calling my mother.", comment: "Sau “put off” bạn cần dùng động từ thêm -ing, nên “to call” phải đổi thành “calling”.", suggestion: "He put off the meeting until Friday.")
    static let missedWords = [("landslide", "vụ lở đất"), ("respectively", "theo thứ tự lần lượt"), ("shrewd", "khôn ngoan sắc sảo")].map { Choice(id: $0, text: $1) }

    static let sampleDraft = Draft(
        text: "go stargazing", vi: "đi ngắm sao", en: "to go out at night to look at the stars",
        hint: "Dùng khi ra ngoài buổi tối chỉ để ngắm sao.", kind: "c",
        samples: [Sample(en: "We went stargazing on the beach last night.", vi: "Tối qua chúng tôi đi ngắm sao trên bãi biển."),
                  Sample(en: "You need a dark, clear sky to go stargazing.", vi: "Bạn cần bầu trời tối và quang để đi ngắm sao.")],
        sounds: [Sound(word: "stargazing", phones: "S T AA1 R G EY2 Z IH0 NG")], ipa: "/ɡoʊ ˈstɑrˌɡeɪzɪŋ/",
        note: "AI viết phần này nên có thể sai. Bạn đọc qua rồi lưu nhé.")

    /// Chấm mọi file `<mã cụm>-<tên>.wav` trong một thư mục của máy build, ghi kết quả ra `cham.txt`.
    static func gradeAll(_ folder: String) async {
        let dir = URL(filePath: folder)
        let files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "wav" }
        var speeds: [String] = []
        for t in ["face prejudice", "Older job seekers often face prejudice from companies that want young staff."] { speeds.append(await Voice.measure(t)) }
        try? speeds.joined(separator: "\n").write(to: dir.appending(path: "toc-do.txt"), atomically: true, encoding: .utf8)
        var out = ""
        let clock = ContinuousClock()
        await readAll(dir)
        await talkAll(dir)
        for f in files.sorted(by: { $0.path < $1.path }) {
            let name = f.deletingPathExtension().lastPathComponent
            guard let audio = Tape.samples(f) else { continue }
            let start = clock.now
            let p = await grade(audio, id: String(name.prefix { $0 != "-" }), sentence: name.contains("-cau") ? 1 : 0)
            let marks = p?.words.flatMap { $0.sounds.map { "\($0.ipa):\($0.score)" } }.joined(separator: " ") ?? ""
            out += "\(name)|\(p?.score ?? -1)|\(p?.raw ?? 0)|\(start.duration(to: clock.now))|\(marks)|\(p?.problem ?? "lỗi")\n"
        }
        try? (out + "xong\n").write(to: dir.appending(path: "cham.txt"), atomically: true, encoding: .utf8)
    }

    /// Cho giọng Kokoro đọc các cụm và câu ví dụ rồi tự chấm, để biết app đọc đúng và mất bao lâu.
    static func readAll(_ dir: URL) async {
        var out = ""
        let clock = ContinuousClock()
        struct Library: Decodable { let cards: [Card] }
        let library: Library? = Core.call("library")
        let cards = library?.cards ?? []
        for (n, id) in (["v67", "t110", "t091"] + cards.enumerated().filter { $0.offset % 47 == 5 }.map(\.element.id)).enumerated() {
            guard let c = cards.first(where: { $0.id == id }) else { continue }
            for (k, text) in [c.text, c.example].enumerated() {
                let start = clock.now
                guard let url = await Narrator.shared.file(text, voice: n % 2 == 0 ? .heart : .michael, sounds: []), let audio = Tape.lowered(url) else {
                    out += "\(id)|\(k)|không đọc được\n"
                    continue
                }
                let took = start.duration(to: clock.now)
                let p = await grade(audio, id: id, sentence: k == 0 ? 0 : c.exampleNo ?? 1)
                out += "\(id)|\(k)|điểm \(p?.score ?? -1)|đọc \(Double(audio.count) / 16000) giây|mất \(took)|\(text)\n"
            }
        }
        for text in ["We zorbify it.", "It costs $5 at 7:30 p.m.", "chatbots"] {
            let url = await Narrator.shared.file(text, voice: .heart, sounds: [])
            out += "chữ lạ: \(url.flatMap(Tape.lowered).map { "đọc \(Double($0.count) / 16000) giây" } ?? "KHÔNG ĐỌC ĐƯỢC")|\(text)\n"
        }
        try? out.write(to: dir.appending(path: "giong-doc.txt"), atomically: true, encoding: .utf8)
    }

    /// Chấm một cụm trong kho, hoặc câu ví dụ của nó.
    private static func grade(_ audio: [Float], id: String, sentence: Int) async -> Pronunciation? {
        guard let t = Grader.target(id, sentence: sentence) else { return nil }
        return await Grader.shared.grade(audio, text: t.text, ipa: t.ipa)
    }

    /// Đọc câu của người học trong từng bài luyện nói rồi chấm: đúng câu thì phải đạt, chấm với câu khác thì không.
    static func talkAll(_ dir: URL) async {
        var out = ""
        for talk in TalkBook.bundled {
            let checked = await TalkBook.check(title: talk.title, lines: talk.lines)
            if let e = checked.error { out += "\(talk.id)|LỖI|\(e)\n" }
            let mine = checked.lines.filter(\.me)
            for (l, other) in zip(mine.prefix(2), mine.dropFirst()) {
                guard let url = await Narrator.shared.file(l.en, voice: .heart, sounds: [], ipa: l.ipa ?? ""), let audio = Tape.lowered(url) else {
                    out += "\(talk.id)|không đọc được|\(l.en)\n"
                    continue
                }
                // So giọng mẫu với chính nó: phải so được và không có góp ý nhấn nhá nào.
                let sample = await Grader.shared.melody(url, text: l.en, ipa: l.ipa ?? "")
                let right = await Grader.shared.grade(audio, text: l.en, ipa: l.ipa ?? "", sample: sample)
                let wrong = await Grader.shared.grade(audio, text: other.en, ipa: other.ipa ?? "")
                let weak = (right?.fixes ?? []).map { "\($0.word) /\($0.ipa)/ \($0.score)" }.joined(separator: ", ")
                out += "\(talk.id)|đúng \(right?.score ?? -1)|khác câu \(wrong?.score ?? -1)|\(l.en)|\(weak)|nhấn nhá \(right?.melody?.tips.count ?? -1)\n"
            }
        }
        try? out.write(to: dir.appending(path: "luyen-noi.txt"), atomically: true, encoding: .utf8)
    }

    /// Chuẩn bị dữ liệu mẫu trước khi chụp.
    static func prepare() {
        // Không ghi gì thì chụp giao diện tối, để ảnh so được với các bản trước.
        if name != nil {
            let args = ProcessInfo.processInfo.arguments
            let light = args.firstIndex(of: "-theme").map { $0 + 1 < args.count && args[$0 + 1] == "light" } ?? false
            Appearance.store.set((light ? Appearance.light : .dark).rawValue, forKey: Appearance.key)
        }
        if name == "talk-run" || name == "add-run" || name == "add-refused" { URLProtocol.registerClass(FakeAI.self) }
        let args = ProcessInfo.processInfo.arguments
        if let g = args.firstIndex(of: "-grade"), g + 1 < args.count { Task.detached { await gradeAll(args[g + 1]) } }
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-prep"), i + 1 < a.count else { return }
        let steps = a[i + 1]
        for s in steps.split(separator: ",") {
            switch s {
            case "profile": Core.run("profile", ["level": "B1", "topics": allTopics.map(\.id)])
            case "path": Core.run("path", ["purpose": "ielts", "minutes": 15, "examIn": 400, "level": "B1"])
            case "path-late": Core.run("path", ["purpose": "ielts", "minutes": 10, "examIn": 20, "level": "B1"])
            case "goal": Core.run("goal", ["n": 5])
            case "levels": for n in 1...3 { Core.run("level_end", ["n": n, "right": 10, "total": 10]) }
            case "demo": Core.run("demo")
            case "quiz": Core.run("mode", ["quiz": true])
            case "full": Core.run("mode", ["quiz": false])
            case "next": Core.run("next")
            case "own": Core.run("own_save", sampleDraft.args)
            case "vocab":
                let t: TestWords? = Core.call("vocab_words", ["salt": 1])
                let answers = (t?.words ?? []).map { ($0.text, $0.text.count <= 7 ? $0.answer : "") }
                Core.run("vocab_score", ["answers": Dictionary(uniqueKeysWithValues: answers)])
            case "exam-draft": Core.run("exam_draft", ["id": "vstep1", "draft": ["parts": [0], "answers": ["1": "A"], "flags": [2], "left": 700, "at": 0]])
            case "exam-done":
                for (id, parts) in [("ielts1", [0]), ("toeic1", [0, 1, 2])] {
                    let page: ExamPage? = Core.call("exam", ["id": id])
                    var given: [String: String] = [:]
                    for q in page?.exam.pages(parts).flatMap(\.group.questions) ?? [] where q.n % 5 != 0 {
                        given["\(q.n)"] = q.n % 3 == 0 ? (q.options.last { $0.k != q.answer[0] }?.k ?? "glass") : q.answer[0]
                    }
                    Core.run("exam_submit", ["id": id, "parts": parts, "answers": given, "seconds": 1384])
                }
            case "read":
                let r: ReadingPage? = Core.call("reading")
                Core.run("reading_done", ["id": r?.reading?.id ?? ""])
            case "few":
                var home = Look()
                home.ipa = false
                home.definition = false
                home.upper = true
                Core.run("look", ["home": home.dictionary, "lock": home.dictionary, "minutes": 30])
            case "all":
                var every = Look()
                every.kind = true
                Core.run("look", ["home": every.dictionary, "lock": every.dictionary, "minutes": 5])
            case "pass":
                let t: Today? = Core.call("today")
                if let c = t?.new.first { Core.run("pass", ["id": c.id]) }
            case "right", "wrong":
                let t: Timetable? = Core.call("timeline", ["count": 1])
                if let c = t?.entries.first?.card.id {
                    Core.run("answer", ["id": c, "choice": s == "right" ? c : "", "widget": true])
                }
            default: break
            }
        }
    }
}

/// `quiz-<câu>-<chọn>`: mở bài kiểm tra ở một câu, `right` hoặc `wrong` là đã bấm Kiểm tra.
private struct QuizShot: View {
    let name: String

    var body: some View {
        let p = name.split(separator: "-").map(String.init)
        QuizView(level: 1, at: Int(p[1]) ?? 0, shown: p.count > 2 ? p[2] == "right" : nil)
    }
}

/// Từng vòng của phần học từ: `round-<bước>-<mã cụm>`, thêm `-right`, `-near` hoặc `-wrong` khi đã trả lời.
struct RoundShot: View {
    @EnvironmentObject private var model: Model
    let name: String

    var body: some View {
        let p = name.split(separator: "-").map(String.init)
        if let c = model.card(p[2]) {
            let end = p.count > 3 ? p[3] : ""
            let outcome: TypeRound.Outcome? = ["right": .right, "near": .near, "wrong": .wrong][end]
            let text = ["right": c.text, "near": String(c.text.dropLast()), "wrong": "make it"][end] ?? ""
            LessonView(cards: [c], pose: .init(step: p[1], shown: outcome, text: text))
        }
    }
}

/// `flash` là màn chọn bộ thẻ. `flash-<mặt>-<mã cụm>` là một thẻ: `quiz`, `seen`, `front`, `back` hoặc `end`.
struct FlashShot: View {
    let name: String

    var body: some View {
        let p = name.split(separator: "-").map(String.init)
        if p.count > 2 {
            FlashcardView(pose: .init(recalling: !["quiz", "seen"].contains(p[1]), card: p[2], flipped: p[1] == "back", seen: p[1] == "seen", end: p[1] == "end"))
        } else {
            FlashcardView()
        }
    }
}

/// Câu hỏi cho nghĩa Việt để chọn cụm tiếng Anh, trên mọi khung. Bốn đáp án là các cụm dài nhất.
struct ReverseGallery: View {
    let card: Card

    var body: some View {
        let c = (0..<4).map { Choice(id: "\($0)", text: card.text) }
        let e = Entry(home: Look(), lock: Look(), start: 0, kind: "ask", card: card, four: c, two: Array(c.prefix(2)),
                      correct: true, advanced: false, quizMode: true, count: 1, needed: 3, ask: card.vi, tail: "tiếng Anh là gì?")
        VStack(spacing: 10) {
            HomeFrame(entry: e).frame(width: 364, height: 300)
            HomeFrame(entry: e, compact: true).frame(width: 364)
            HomeCard(entry: e, compact: true).padding(12).frame(width: 321, height: 148)
                .background { BoardSky() }.clipShape(.rect(cornerRadius: 24))
            LockCard(entry: e).frame(width: 172, height: 76).foregroundStyle(.white).background(Color.black)
            LockCard(entry: e).frame(width: 157, height: 72).foregroundStyle(.white).background(Color.black)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0x24364F))
    }
}

/// Một cụm dài trên mọi khung, ở cỡ iPhone thường và cỡ iPhone nhỏ nhất, để kiểm chữ có bị cắt không.
struct FitGallery: View {
    let card: Card

    private func entry(_ kind: String) -> Entry {
        let c = Choice(id: card.id, text: card.en)
        return Entry(home: Look(), lock: Look(), start: 0, kind: kind, card: card, four: [c, c, c, c], two: [c, c],
                     correct: true, advanced: false, quizMode: kind != "full", count: 1, needed: 3)
    }

    var body: some View {
        VStack(spacing: 6) {
            medium("full", 370, 160, board: true)
            medium("result", 370, 160, board: true)
            medium("ask", 370, 160, board: true)
            medium("full", 321, 148)
            HStack(spacing: 6) {
                lock("full", 172, 76)
                lock("full", 157, 72)
            }
            HStack(spacing: 6) {
                lock("result", 172, 76)
                lock("ask", 157, 72)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0x24364F))
    }

    private func medium(_ kind: String, _ w: CGFloat, _ h: CGFloat, board: Bool = false) -> some View {
        HomeCard(entry: entry(kind), compact: true, board: board).padding(.horizontal, 12).padding(.vertical, board ? 10 : 12).frame(width: w, height: h)
            .background { BoardSky() }.clipShape(.rect(cornerRadius: 24))
    }

    private func lock(_ kind: String, _ w: CGFloat, _ h: CGFloat) -> some View {
        LockCard(entry: entry(kind)).frame(width: w, height: h).foregroundStyle(.white).background(Color.black)
    }
}

/// Khung to với cụm từ ngắn tới dài. Để kiểm cụm dùng hết chiều ngang rồi mới xuống dòng.
struct WidthGallery: View {
    @EnvironmentObject private var model: Model
    let ids: [String]
    var kind = "full"
    var look: Look = {
        var l = Look()
        l.upper = true
        l.kind = true
        return l
    }()

    var body: some View {
        VStack(spacing: 10) {
            ForEach(ids, id: \.self) { id in
                if let c = model.card(id) {
                    let four = ids.compactMap { model.card($0) }.map { Choice(id: $0.id, text: $0.en) }
                    HomeCard(entry: Entry(home: look, lock: look, start: 0, kind: kind, card: c, four: four, two: Array(four.prefix(2)),
                                          correct: false, advanced: false, quizMode: kind != "full", count: 0, needed: 3), compact: true, board: true)
                        .padding(.horizontal, 12).padding(.vertical, 10).frame(width: 370, height: 160)
                        .background { BoardSky() }.clipShape(.rect(cornerRadius: 24))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0x24364F))
    }
}

/// Cụm khung to đang giữ (ở trên) và cụm widget sẽ hiện lúc này, sau 10 phút, sau 1 giờ. Ba dòng cuối phải nằm trong hai dòng đầu.
struct HeldShot: View {
    @State private var lines: [String] = []
    @State private var entry: Entry?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(lines, id: \.self) { Text($0).font(.system(size: 17)) }
            if let entry { HomeFrame(entry: entry, compact: true) }
        }
        .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity).foregroundStyle(Color.cream).night()
        .task {
            await Board.refresh(start: true)
            guard let state = Activity<BoardAttributes>.activities.first?.content.state, let note = BoardNote.current else {
                lines = ["Không có khung"]
                return
            }
            entry = state.now
            lines = ["Khung lúc này: \(state.now.card.text)", "Khung cụm sau: \(state.later?.card.text ?? "không có")"]
                + [0, 10, 60].map { m in
                    let shown = note.entries(from: .now + Double(m) * 60).first
                    return "Widget sau \(m) phút: \(shown?.card.text ?? "không có")"
                }
        }
    }
}

/// Mọi trạng thái của hai widget, đúng kích thước thật.
struct WidgetGallery: View {
    private var all: [Entry] {
        let t: Timetable? = Core.call("timeline", ["count": 24])
        return t?.entries ?? []
    }

    var body: some View {
        let e = all
        VStack(spacing: 10) {
            if let first = e.first {
                HomeFrame(entry: first).frame(width: 364, height: 300)
                HomeFrame(entry: first, compact: true).frame(width: 364)
            }
            LazyVGrid(columns: [GridItem(.fixed(172)), GridItem(.fixed(172))], spacing: 8) {
                ForEach(Array(e.prefix(6).enumerated()), id: \.0) { _, x in
                    LockCard(entry: x).frame(width: 160, height: 72).foregroundStyle(.white).background(Color.black)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0x24364F))
    }
}
#endif
