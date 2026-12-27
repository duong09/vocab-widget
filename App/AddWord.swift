import SwiftUI

/// Ô nhập chữ theo khung của app.
struct Field: View {
    let name: String
    @Binding var text: String
    var hint = ""
    var lines = 1...3
    var english = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mist)
            TextField(hint, text: $text, axis: .vertical)
                .font(.system(size: 17)).lineLimit(lines)
                .textInputAutocapitalization(english ? .never : .sentences).autocorrectionDisabled(english)
                .padding(.horizontal, 14).padding(.vertical, 12).frame(minHeight: 48)
                .background(Color(hex: 0x112B4B), in: .rect(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(hex: 0x46638D), lineWidth: 1.5))
                .accessibilityLabel(name)
        }
    }
}

/// Thanh trên của các màn hình mở kín: nút thoát và tên.
struct TopBar: View {
    let title: String
    let close: () -> Void

    var body: some View {
        HStack {
            Button(action: close) {
                Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Thoát")
            Spacer()
            Text(title).font(.system(size: 16, weight: .semibold))
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .foregroundStyle(Color.cream)
    }
}

/// Gõ một từ hay cụm, app viết nghĩa, phiên âm và câu ví dụ, người học xem lại rồi lưu.
struct AddWord: View {
    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State var text = ""
    @State var draft: Draft?
    @State private var known: Card?
    @State private var saved: Card?
    @State private var busy = false
    @State private var problem = ""
    @State private var lesson: Card?
    @FocusState private var typing: Bool

    private struct Found: Decodable { let card: Card? }
    private struct Reply: Decodable { var id: String?; var error: String? }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                TopBar(title: draft == nil ? "Thêm từ muốn học" : draft?.id.isEmpty == false ? "Sửa từ của bạn" : "Xem lại rồi lưu") { dismiss() }
                if let saved {
                    finished(saved)
                } else if draft != nil {
                    editor
                } else {
                    entry
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(Color.cream)
            .night()
            .toolbar(.hidden, for: .navigationBar)
        }
        .fullScreenCover(item: $lesson, onDismiss: { dismiss() }) { LessonView(card: $0) }
        .onDisappear { Voice.stop() }
    }

    // MARK: Nhập từ

    private var entry: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Bạn muốn học\ntừ hay cụm nào?").font(.title(32)).foregroundStyle(.white)
                Field(name: "Từ hoặc cụm tiếng Anh", text: $text, hint: "ví dụ: go stargazing", lines: 1...2, english: true)
                    .focused($typing).submitLabel(.done)
                    .onChange(of: text) { _, now in
                        // Ô nhiều dòng thì phím xong chèn dấu xuống dòng, nên coi đó là bấm tạo.
                        if now.contains("\n") {
                            text = now.replacingOccurrences(of: "\n", with: "")
                            create()
                        }
                        known = nil
                        problem = ""
                    }
                if let known {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Cụm này đã có trong kho").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mist)
                            .padding(.horizontal, 20).padding(.top, 14)
                        CardRow(card: known)
                    }
                    .panel()
                    if known.rank == 0 {
                        Button("Học cụm này hôm nay") {
                            model.change("promote", ["id": known.id])
                            saved = model.card(known.id)
                        }
                        .buttonStyle(GoldButton())
                    } else {
                        Text("Bạn đã học cụm này rồi.").font(.system(size: 15)).foregroundStyle(Color.mist)
                    }
                } else {
                    Button(action: create) {
                        if busy { ProgressView().tint(Color.ink) } else { Text("Tạo nội dung học") }
                    }
                    .buttonStyle(GoldButton())
                    .disabled(busy || text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if !problem.isEmpty { Text(problem).font(.system(size: 15)).foregroundStyle(Color.bad) }
                if !AI.ready { KeyHint(text: "Có khóa AI miễn phí thì app tự viết nghĩa tiếng Việt và ba câu ví dụ. Chưa có thì app lấy từ từ điển mở, phần thiếu bạn tự điền.") }
            }
        }
        .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
        .onAppear { if text.isEmpty { typing = true } }
    }

    private func create() {
        let word = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !busy, !word.isEmpty else { return }
        typing = false
        problem = ""
        if let c = find(word) {
            known = c
            return
        }
        busy = true
        Task {
            defer { busy = false }
            do {
                let d = try await Writer.draft(word)
                // AI có thể đưa về dạng gốc đã có sẵn trong kho.
                if let c = find(d.text) { known = c } else { draft = d }
            } catch { problem = error.localizedDescription }
        }
    }

    private func find(_ word: String) -> Card? {
        let f: Found? = Core.call("own_find", ["text": word])
        return f?.card
    }

    // MARK: Xem và sửa

    private var editing: Binding<Draft> { Binding { draft ?? Draft() } set: { draft = $0 } }

    private var editor: some View {
        VStack(spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let note = draft?.note, !note.isEmpty {
                        Text(note).font(.system(size: 14)).foregroundStyle(Color.mist)
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        Field(name: "Từ hoặc cụm", text: editing.text, english: true)
                        Field(name: "Nghĩa tiếng Anh", text: editing.en, english: true)
                        Field(name: "Nghĩa tiếng Việt", text: editing.vi)
                        Button { Voice.say(editing.wrappedValue.text) } label: { Label("Nghe từ này", systemImage: "speaker.wave.2.fill") }
                            .buttonStyle(QuietButton())
                    }
                    .padding(16).panel()
                    ForEach(editing.wrappedValue.samples.indices, id: \.self) { i in
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text("Câu ví dụ \(i + 1)").font(.system(size: 16, weight: .bold))
                                Spacer()
                                if editing.wrappedValue.samples.count > 1 {
                                    Button { draft?.samples.remove(at: i) } label: {
                                        Image(systemName: "trash").frame(width: 44, height: 44).contentShape(.rect)
                                    }
                                    .foregroundStyle(Color.bad).accessibilityLabel("Bỏ câu ví dụ \(i + 1)").padding(.vertical, -10)
                                }
                            }
                            Field(name: "Câu tiếng Anh", text: sample(i).en, hint: "Câu có chứa từ này")
                            Field(name: "Bản dịch", text: sample(i).vi, hint: "Có thể để trống")
                        }
                        .padding(16).panel()
                    }
                    if editing.wrappedValue.samples.count < 3 {
                        Button { draft?.samples.append(Sample()) } label: { Label("Thêm câu ví dụ", systemImage: "plus") }.buttonStyle(QuietButton())
                    }
                    Text("Mỗi lần ôn, app dùng một câu ví dụ khác.").font(.system(size: 14)).foregroundStyle(Color.mist)
                }
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
            if !problem.isEmpty {
                Text(problem).font(.system(size: 15)).foregroundStyle(Color.bad).frame(maxWidth: .infinity, alignment: .leading)
            }
            Button(draft?.id.isEmpty == false ? "Lưu thay đổi" : "Lưu và học hôm nay", action: save).buttonStyle(GoldButton())
        }
    }

    /// Đọc theo vị trí có thể vừa bị xóa, nên phải kiểm trước.
    private func sample(_ i: Int) -> Binding<Sample> {
        Binding { draft.flatMap { $0.samples.indices.contains(i) ? $0.samples[i] : nil } ?? Sample() } set: {
            if draft?.samples.indices.contains(i) == true { draft?.samples[i] = $0 }
        }
    }

    private func save() {
        guard let draft else { return }
        let r: Reply? = Core.call("own_save", draft.args)
        guard let id = r?.id, r?.error == nil else {
            problem = r?.error ?? "Không lưu được. Bạn thử lại nhé."
            return
        }
        model.change("today")
        if draft.id.isEmpty { saved = model.card(id) } else { dismiss() }
    }

    // MARK: Đã lưu

    private func finished(_ c: Card) -> some View {
        VStack(spacing: 14) {
            Spacer()
            Moon(happy: true, size: 96).padding(.bottom, 10)
            Text("Đã đưa vào hôm nay").font(.title(32)).foregroundStyle(.white)
            Text(c.text).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.gold)
            if !c.ipa.isEmpty { Text(c.ipa).font(.system(size: 17)).foregroundStyle(Color.mist) }
            Text(c.mute == true
                ? "Từ điển phát âm chưa có đủ chữ trong cụm này, nên phần học bỏ qua vòng chấm phát âm. Bạn vẫn nghe đọc được."
                : "Từ này đứng đầu danh sách hôm nay, cả trong app và widget.")
                .font(.system(size: 16)).foregroundStyle(Color.mist).multilineTextAlignment(.center)
            Spacer()
            Button("Học ngay") { lesson = c }.buttonStyle(GoldButton())
            Button("Thêm từ khác") {
                text = ""
                draft = nil
                saved = nil
                known = nil
            }
            .buttonStyle(QuietButton())
        }
    }
}

/// Lời mời nhập khóa AI, mở thẳng trang nhập.
struct KeyHint: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text).font(.system(size: 14)).foregroundStyle(Color.mist)
            NavigationLink { KeyView() } label: { Label("Nhập khóa AI miễn phí", systemImage: "key.fill") }.buttonStyle(QuietButton())
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).panel()
    }
}

/// Nơi nhập khóa Gemini. Khóa do người dùng tự lấy và chỉ nằm trong iPhone.
struct KeyView: View {
    @State private var key = ""
    @State private var has = AI.ready
    @State private var busy = false
    @State private var message = ""
    @State private var good = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Khóa AI miễn phí").font(.title(32)).foregroundStyle(.white)
                Text("Dùng để viết nội dung cho từ bạn thêm, chấm câu bạn viết và soạn bài đọc theo cụm hôm nay. Phần còn lại của app chạy không cần khóa.")
                    .font(.system(size: 15)).foregroundStyle(Color.mist)
                VStack(alignment: .leading, spacing: 12) {
                    step(1, "Bấm nút dưới đây, đăng nhập Google rồi đồng ý điều khoản nếu được hỏi.")
                    step(2, "Có sẵn khóa trong danh sách thì bấm vào để chép. Chưa có thì bấm Create API key rồi chép. Không cần nhập thẻ, đừng bật thanh toán (billing).")
                    step(3, "Quay lại đây, dán khóa vào ô dưới rồi bấm Kiểm tra và lưu.")
                    Link(destination: URL(string: "https://aistudio.google.com/apikey")!) { Label("Mở trang lấy khóa của Google", systemImage: "arrow.up.right.square") }
                        .buttonStyle(QuietButton())
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).panel()
                SecureField(has ? "Đã có khóa. Dán khóa khác để thay" : "Dán khóa vào đây", text: $key)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(.horizontal, 14).frame(minHeight: 52)
                    .background(Color(hex: 0x112B4B), in: .rect(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(hex: 0x46638D), lineWidth: 1.5))
                Button(action: save) {
                    if busy { ProgressView().tint(Color.ink) } else { Text("Kiểm tra và lưu") }
                }
                .buttonStyle(GoldButton()).disabled(busy || key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if !message.isEmpty { Text(message).font(.system(size: 15)).foregroundStyle(good ? Color.good : .bad) }
                if has {
                    Button("Xóa khóa khỏi iPhone", role: .destructive) {
                        KeyStore.delete()
                        has = false
                        good = true
                        message = "Đã xóa khóa."
                    }
                    .buttonStyle(QuietButton())
                }
                Text("Ở gói miễn phí, Google có thể dùng câu bạn gửi để cải thiện dịch vụ và có thể có người đọc. Vì vậy đừng viết tên thật, địa chỉ hay chuyện riêng. App chỉ gửi từ, câu và đoạn văn cần xử lý. Khóa nằm trong Keychain của iPhone, không gửi đi đâu ngoài Google. Google yêu cầu người dùng đủ 18 tuổi.")
                    .font(.system(size: 14)).foregroundStyle(Color.mist)
            }
            .padding(20)
        }
        .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
        .foregroundStyle(Color.cream)
        .night()
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private func step(_ n: Int, _ s: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)").font(.system(size: 15, weight: .bold)).foregroundStyle(Color.gold)
            Text(s).font(.system(size: 15))
        }
    }

    private func save() {
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        busy = true
        message = ""
        Task {
            defer { busy = false }
            do {
                try await AI.test(k)
                good = KeyStore.save(k)
                has = good
                message = good ? "Khóa dùng được, đã lưu." : "Khóa đúng nhưng iPhone không cho lưu. Bạn mở lại app rồi thử nhé."
                if good { key = "" }
            } catch {
                good = false
                message = error.localizedDescription
            }
        }
    }
}
