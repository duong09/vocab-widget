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
    @State private var file: BackupFile?
    @State private var saving = false
    @State private var picking = false
    @State private var message = ""
    @State private var good = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Sao lưu tiến độ").font(.title(32)).foregroundStyle(.white)
                Text("Dùng khi đổi điện thoại hoặc cài lại app. Tệp có tiến độ, lộ trình, từ của tôi và kết quả luyện đề. Khóa AI không nằm trong tệp.")
                    .font(.system(size: 16)).foregroundStyle(Color.mist)
                if model.today.onboarded {
                    Button("Lưu ra tệp", action: save).buttonStyle(GoldButton())
                    Button { picking = true } label: { Text("Khôi phục từ tệp").frame(maxWidth: .infinity) }.buttonStyle(QuietButton())
                } else {
                    Button("Khôi phục từ tệp") { picking = true }.buttonStyle(GoldButton())
                }
                if !message.isEmpty {
                    Label(message, systemImage: good ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 16)).foregroundStyle(good ? Color.good : .bad)
                }
                Text("Khôi phục sẽ gộp tệp vào tiến độ đang có, không xóa cụm nào bạn đã thuộc. Nên lưu tệp vào iCloud Drive hoặc gửi cho chính bạn, vì xóa app là mất tệp chỉ nằm trong máy.")
                    .font(.system(size: 14)).foregroundStyle(Color.mist)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Color.cream)
        .night()
        .toolbarBackground(.hidden, for: .navigationBar)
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
            if problem == nil { model.refresh() }
        }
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
