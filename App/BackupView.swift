import SwiftUI
import UniformTypeIdentifiers

/// Tệp sao lưu. Nội dung do lõi viết, giao diện chỉ chuyển đi.
struct BackupFile: FileDocument {
    static let readableContentTypes = [UTType.json]
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let d = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = d
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

enum Backup {
    /// Bản sao lưu thật chỉ vài trăm KB. Tệp lớn hơn nhiều là chọn nhầm.
    private static let most = 20_000_000

    static var name: String { "Sumhy-\(Date.now.formatted(.iso8601.year().month().day()))" }

    static func make() -> BackupFile? {
        guard let backup = Core.object("backup")?["backup"], let d = try? JSONSerialization.data(withJSONObject: backup) else { return nil }
        return BackupFile(data: d)
    }

    /// Trả về lời báo lỗi, trống khi khôi phục được.
    static func restore(_ url: URL) -> String? {
        let open = url.startAccessingSecurityScopedResource()
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= most, let d = try? Data(contentsOf: url),
              let remote = try? JSONSerialization.jsonObject(with: d)
        else { return "Không đọc được tệp này. Bạn chọn tệp có tên bắt đầu bằng Sumhy nhé." }
        guard let reply = Core.object("restore", ["remote": remote]) else { return "Không khôi phục được. Bạn mở lại app rồi thử nhé." }
        return (reply["error"] ?? reply["saveError"]) as? String
    }
}

struct BackupView: View {
    @EnvironmentObject private var model: Model
    @ObservedObject private var cloud = Cloud.shared
    /// Bản đang được hỏi có khôi phục không.
    @State var picked: SavedCopy?
    @State private var file: BackupFile?
    @State private var saving = false
    @State private var picking = false
    @State private var message = ""
    @State private var good = false

    private var busy: Bool { cloud.status == .working }
    private var onAccount: Bool { cloud.account != nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Sao lưu tiến độ").font(.title(32)).foregroundStyle(Color.snow)
                if !message.isEmpty {
                    Label(message, systemImage: good ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 16)).foregroundStyle(good ? Color.good : .gold)
                }
                if onAccount {
                    account
                    Text("Ra tệp").font(.system(size: 20, weight: .semibold)).padding(.top, 16)
                }
                files
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Color.cream)
        .night()
        .toolbarBackground(.hidden, for: .navigationBar)
        .task(id: cloud.account?.uid) { await cloud.loadCopies() }
        .confirmationDialog(picked.map { "Khôi phục bản \(Self.time($0.at))?" } ?? "", isPresented: Binding { picked != nil } set: { if !$0 { picked = nil } }, titleVisibility: .visible, presenting: picked) { copy in
            Button("Khôi phục") { restore(copy) }
        } message: { _ in
            Text("App gộp bản này vào tiến độ đang có, không xóa cụm nào bạn đã thuộc. Từ của tôi đã xóa sau lúc sao lưu sẽ hiện lại.")
        }
        .fileExporter(isPresented: $saving, document: file, contentType: .json, defaultFilename: Backup.name) { result in
            switch result {
            case .success: show("Đã lưu tệp.", good: true)
            case .failure: show("Chưa lưu được tệp. Bạn chọn thư mục khác rồi thử lại nhé.", good: false)
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else {
                show("Không mở được tệp. Bạn thử lại nhé.", good: false)
                return
            }
            let problem = Backup.restore(url)
            show(problem ?? "Đã khôi phục. Tiến độ trong tệp đã gộp vào máy này.", good: problem == nil)
            guard problem == nil else { return }
            model.refresh()
            cloud.later()
        }
    }

    // MARK: Trên tài khoản

    @ViewBuilder private var account: some View {
        Text("Trên tài khoản").font(.system(size: 20, weight: .semibold))
        Text("App tự lưu mỗi ngày một bản, giữ tối đa 7 bản. Đổi máy hay cài lại app, bạn đăng nhập là lấy lại được.")
            .font(.system(size: 16)).foregroundStyle(Color.mist)
        if model.today.onboarded {
            Button(busy ? "Đang kết nối..." : "Sao lưu ngay", action: backUp).buttonStyle(GoldButton()).disabled(busy)
        }
        shelf.frame(maxWidth: .infinity, alignment: .leading).panel()
    }

    @ViewBuilder private var shelf: some View {
        switch cloud.shelf {
        case .loading where cloud.copies.isEmpty:
            HStack(spacing: 12) {
                ProgressView().tint(.gold)
                Text("Đang tải danh sách...").font(.system(size: 16)).foregroundStyle(Color.mist)
            }
            .padding(16)
        case .failed(let text):
            VStack(alignment: .leading, spacing: 12) {
                AccountMessage(text: text)
                Button("Thử lại") { Task { await cloud.loadCopies() } }.buttonStyle(QuietButton())
            }
            .padding(16)
        case .ready where cloud.copies.isEmpty:
            Text("Chưa có bản nào trên tài khoản.").font(.system(size: 16)).foregroundStyle(Color.mist).padding(16)
        default:
            VStack(spacing: 0) {
                ForEach(cloud.copies) { copy in
                    Button { picked = copy } label: { row(copy) }.buttonStyle(.plain).disabled(busy)
                    if copy != cloud.copies.last { Divider().overlay(Color.line) }
                }
            }
        }
    }

    private func row(_ copy: SavedCopy) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Self.time(copy.at)).font(.system(size: 16, weight: .semibold))
                Text(copy.slot.name).font(.system(size: 14)).foregroundStyle(Color.mist)
            }
            Spacer(minLength: 0)
            Text("Khôi phục").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.gold)
        }
        .padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 60).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private static let clock: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "dd/MM/yyyy HH:mm"
        return f
    }()

    private static func time(_ date: Date) -> String { clock.string(from: date) }

    private func backUp() {
        Task {
            let problem = await cloud.backUp(.manual)
            show(problem ?? "Đã sao lưu lên tài khoản.", good: problem == nil)
            if problem == nil { await cloud.loadCopies() }
        }
    }

    private func restore(_ copy: SavedCopy) {
        Task {
            let problem = await cloud.restore(copy)
            show(problem ?? "Đã khôi phục. Bản sao lưu đã gộp vào tiến độ đang có.", good: problem == nil)
        }
    }

    // MARK: Ra tệp

    @ViewBuilder private var files: some View {
        Text("Tệp có tiến độ, lộ trình, từ của tôi và kết quả luyện đề. Khóa AI không nằm trong tệp.")
            .font(.system(size: 16)).foregroundStyle(Color.mist)
        if onAccount {
            if model.today.onboarded { quiet("Lưu ra tệp", save) }
            quiet("Khôi phục từ tệp") { picking = true }
        } else if model.today.onboarded {
            Button("Lưu ra tệp", action: save).buttonStyle(GoldButton())
            quiet("Khôi phục từ tệp") { picking = true }
        } else {
            Button("Khôi phục từ tệp") { picking = true }.buttonStyle(GoldButton())
        }
        Text("Khôi phục sẽ gộp tệp vào tiến độ đang có, không xóa cụm nào bạn đã thuộc. Nên lưu tệp vào iCloud Drive hoặc gửi cho chính bạn, vì xóa app là mất tệp chỉ nằm trong máy.")
            .font(.system(size: 14)).foregroundStyle(Color.mist)
    }

    private func quiet(_ name: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Text(name).frame(maxWidth: .infinity) }.buttonStyle(QuietButton())
    }

    private func save() {
        file = Backup.make()
        saving = file != nil
        if file == nil { show("Không đọc được tiến độ. Bạn mở lại app rồi thử nhé.", good: false) }
    }

    private func show(_ text: String, good: Bool) {
        message = text
        self.good = good
    }
}
