import SwiftUI

/// Tranh minh họa của một cụm: tranh có sẵn nằm trong thư mục `tranh` của app, hình của từ tự thêm nằm trong máy.
/// Nghĩa trừu tượng thì cụm có thể không có tranh.
struct Picture: View {
    let id: String
    var radius: CGFloat = 20

    private static let cache = NSCache<NSString, UIImage>()

    private static func file(_ id: String) -> URL? {
        if let own = drawn(id), FileManager.default.fileExists(atPath: own.path(percentEncoded: false)) { return own }
        return Bundle.main.url(forResource: id, withExtension: "webp", subdirectory: "tranh")
    }

    private static let store = try? FileManager.default
        .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appending(path: "tranh")

    private static func drawn(_ id: String) -> URL? { store?.appending(path: "\(id).jpg") }

    /// Lưu hình vừa vẽ cho một từ tự thêm.
    static func keep(_ image: UIImage, for id: String) throws {
        guard let store, let url = drawn(id), let data = image.jpegData(compressionQuality: 0.8) else {
            throw AIError(text: "Không lưu được hình lên iPhone. Bạn thử lại nhé.")
        }
        try FileManager.default.createDirectory(at: store, withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        cache.removeObject(forKey: id as NSString)
    }

    static func drop(_ id: String) {
        if let url = drawn(id) { try? FileManager.default.removeItem(at: url) }
        cache.removeObject(forKey: id as NSString)
    }

    /// Mã các cụm có tranh, để lõi chọn thẻ đố hình.
    static var ids: [String] {
        let own = store.flatMap { try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil) } ?? []
        return bundled + own.map { $0.deletingPathExtension().lastPathComponent }
    }

    private static let bundled = (Bundle.main.urls(forResourcesWithExtension: "webp", subdirectory: "tranh") ?? [])
        .map { $0.deletingPathExtension().lastPathComponent }

    static func has(_ id: String) -> Bool { file(id) != nil }

    private static func image(_ id: String) -> UIImage? {
        if let ready = cache.object(forKey: id as NSString) { return ready }
        guard let path = file(id)?.path(percentEncoded: false), let image = UIImage(contentsOfFile: path) else { return nil }
        cache.setObject(image, forKey: id as NSString)
        return image
    }

    var body: some View {
        if let image = Self.image(id) {
            // Tranh vẽ theo tỉ lệ 5:4. Khung thấp hơn thì cắt bớt trên dưới.
            Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }
                .clipShape(.rect(cornerRadius: radius)).contentShape(.rect(cornerRadius: radius))
                .accessibilityHidden(true)
        }
    }
}

/// Tranh lớn đầu thẻ. Cụm không có tranh thì không chừa chỗ trống.
struct Banner: View {
    let id: String
    var height: CGFloat = 220
    /// Hình của từ tự thêm có thể vẽ xong lúc màn đang mở.
    @ObservedObject private var painter = Painter.shared

    var body: some View {
        if Picture.has(id) { Picture(id: id).frame(maxWidth: .infinity).frame(height: height) }
    }
}

/// Một cụm trong danh sách kết quả, tranh nhỏ bên trái.
struct PictureRow<Note: View>: View {
    let card: Card
    @ViewBuilder let note: Note

    var body: some View {
        HStack(spacing: 14) {
            if Picture.has(card.id) { Picture(id: card.id, radius: 12).frame(width: 64, height: 52) }
            VStack(alignment: .leading, spacing: 4) {
                Text(card.text).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.cream)
                note
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

/// Câu có chỗ trống, chỗ trống kéo dài và tô vàng.
func gap(_ line: String) -> AttributedString {
    var s = AttributedString(line.replacingOccurrences(of: "____", with: "__________"))
    if let r = s.range(of: "__________") { s[r].foregroundColor = .gold }
    return s
}

/// Chữ đầu của mỗi từ, các chữ còn lại là gạch dưới.
func firstLetters(_ text: String) -> String {
    text.split(separator: " ").map { w in
        String(w.prefix(1)) + w.dropFirst().map { $0.isLetter ? " _" : " \($0)" }.joined()
    }
    .joined(separator: "    ")
}

/// Nút xem chữ đầu của cụm. Bấm rồi thì chỗ đó hiện gợi ý.
struct HintButton: View {
    let text: String
    @Binding var shown: Bool

    var body: some View {
        if shown {
            Text(firstLetters(text)).font(.system(size: 18, weight: .semibold, design: .monospaced)).foregroundStyle(Color.gold)
                .multilineTextAlignment(.center).accessibilityLabel("Gợi ý chữ đầu của mỗi từ")
        } else {
            Button { shown = true } label: { Label("Gợi ý chữ đầu", systemImage: "lightbulb") }.buttonStyle(QuietButton())
        }
    }
}

/// Lời báo sau khi trả lời, có vầng trăng bên trái.
struct Feedback<Content: View>: View {
    let title: String
    let color: Color
    var happy = true
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 14) {
            Moon(happy: happy)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 17, weight: .bold)).foregroundStyle(color)
                content.font(.system(size: 15))
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14).panel(dense: true)
        .accessibilityElement(children: .combine)
    }
}

/// Đầu các màn học: nút thoát, tên bước và một chỗ bên phải.
struct StudyHeader<Trailing: View>: View {
    let title: String
    let onClose: () -> Void
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack {
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityLabel("Thoát")
            Spacer()
            Text(title).font(.system(size: 16, weight: .semibold))
            Spacer()
            trailing.frame(width: 44, height: 44)
        }
        .foregroundStyle(Color.cream)
    }
}

extension StudyHeader where Trailing == Color {
    init(title: String, onClose: @escaping () -> Void) {
        self.init(title: title, onClose: onClose) { Color.clear }
    }
}

/// Thanh nhiều đoạn, mỗi đoạn là một vòng hoặc một thẻ.
struct StepBar: View {
    let done, total: Int
    let name: String

    var body: some View {
        HStack(spacing: total > 10 ? 4 : 6) {
            ForEach(0..<total, id: \.self) { i in
                Capsule().fill(i < done ? Color.gold : Color.veil.opacity(0.14)).frame(height: 6)
            }
        }
        .animation(.snappy, value: done)
        .accessibilityElement().accessibilityLabel("Đã qua \(done) trên \(total) \(name)")
    }
}
