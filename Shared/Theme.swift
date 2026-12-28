import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255, blue: Double(hex & 0xff) / 255)
    }

    /// Màu tự đổi theo giao diện đang dùng. Hệ thống chưa cho biết thì lấy màu tối.
    init(dark: UInt32, light: UInt32) {
        self.init(uiColor: UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .light ? light : dark)) })
    }

    // Không đổi theo giao diện: mảng vàng, chữ trên mảng vàng, nền giả làm Màn hình khóa.
    static let glow = Color(hex: 0xF5BA6E)
    static let ink = Color(hex: 0x14213A)
    static let deep = Color(hex: 0x0A1830)

    // Chữ và biểu tượng.
    static let snow = Color(dark: 0xFFFFFF, light: 0x14213A)
    static let cream = Color(dark: 0xF7F1E6, light: 0x1B2A44)
    static let mist = Color(dark: 0xC3CEDF, light: 0x465670)
    static let haze = Color(dark: 0xB4C0D2, light: 0x465670)
    static let dim = Color(dark: 0x7F90AC, light: 0x64748E)
    static let gold = Color(dark: 0xF5BA6E, light: 0x855000)
    static let label = Color(dark: 0xE0B568, light: 0x855000)
    static let good = Color(dark: 0x8FDCA4, light: 0x1B6B3A)
    static let bad = Color(dark: 0xF79AA0, light: 0xA82F38)
    /// Chữ đặt trên mảng tô bằng `gold`, `good` hoặc `bad`.
    static let onMark = Color(dark: 0x14213A, light: 0xFFFFFF)

    // Nền của thẻ, nút và ô.
    static let panel = Color(dark: 0x11263F, light: 0xFFFFFF)
    static let sheet = Color(dark: 0x0C1E3A, light: 0xFFFFFF)
    static let glass = Color(dark: 0x0B2542, light: 0xFFFFFF)
    static let pill = Color(dark: 0x14253F, light: 0xFFFFFF)
    static let tray = Color(dark: 0x182536, light: 0xFFFFFF)
    static let field = Color(dark: 0x112B4B, light: 0xF3F7FC)
    static let fold = Color(dark: 0x17294A, light: 0xF3F7FC)
    static let chip = Color(dark: 0x1A2F50, light: 0xE4ECF6)
    static let nest = Color(dark: 0x10192A, light: 0xE4ECF6)
    static let lamp = Color(dark: 0x13294A, light: 0xE4ECF6)
    static let badge = Color(dark: 0x3B5270, light: 0xDCE6F2)
    static let onBack = Color(dark: 0x3A3428, light: 0xFDF1DC)
    static let goodBack = Color(dark: 0x1D3D30, light: 0xE1F4E7)
    static let badBack = Color(dark: 0x47242B, light: 0xFCE7E8)

    // Viền, vạch chia và phần chưa đầy của thanh tiến độ.
    static let line = Color(dark: 0x35527A, light: 0xC5D2E3)
    static let soft = Color(dark: 0x2F4B70, light: 0xC5D2E3)
    static let rule = Color(dark: 0x23416A, light: 0xDCE5F0)
    static let frame = Color(dark: 0x3A5E94, light: 0xA9BDD8)
    static let edge = Color(dark: 0x46638D, light: 0x71839E)
    static let trayLine = Color(dark: 0x3B4A60, light: 0xA9BDD8)
    static let dust = Color(dark: 0x5A749C, light: 0x71839E)
    static let track = Color(dark: 0x2A3F63, light: 0xCFDBE9)
    static let step = Color(dark: 0x2A3850, light: 0xCFDBE9)
    static let rim = Color(dark: 0xF9CB6D, light: 0xB36F12)
    static let halo = Color(dark: 0xFFE3A3, light: 0xB36F12)
    /// Lớp phủ mỏng, luôn dùng kèm độ trong.
    static let veil = Color(dark: 0xFFFFFF, light: 0x14213A)
}

/// Giao diện người học chọn. Lưu ở chỗ chung để widget đọc được.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    /// Người học chưa chọn thì giữ giao diện tối như các bản trước.
    static let standard = Appearance.dark
    static let key = "appearance"
    static let store = UserDefaults(suiteName: SharedFolder.place.group) ?? .standard
    static var chosen: Appearance { store.string(forKey: key).flatMap(Appearance.init) ?? standard }

    var id: Self { self }

    var name: String {
        switch self {
        case .system: "Hệ thống"
        case .light: "Sáng"
        case .dark: "Tối"
        }
    }

    /// Trống khi theo hệ thống.
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

extension View {
    /// Ép giao diện đã chọn lên widget. Theo hệ thống thì để iOS tự quyết.
    @ViewBuilder func themed() -> some View {
        if let scheme = Appearance.chosen.scheme {
            environment(\.colorScheme, scheme)
        } else {
            self
        }
    }
}

extension Font {
    static func title(_ size: CGFloat) -> Font { .system(size: size, design: .serif) }
}

/// Một dãy đồi ở chân màn hình.
struct Hills: Shape {
    var height: CGFloat
    var shift: CGFloat

    func path(in r: CGRect) -> Path {
        var p = Path()
        let top = r.maxY - height
        // Đồi thấp thì sóng cũng thấp theo, để hình xem trước cỡ nhỏ không bị gợn quá.
        let wave = min(1, height / 64)
        func y(_ t: CGFloat) -> CGFloat { top + wave * (14 * sin(shift + t * 5) + 7 * sin(shift * 2 + t * 11)) }
        p.move(to: CGPoint(x: r.minX, y: y(0)))
        for i in 1...24 {
            let t = CGFloat(i) / 24
            p.addLine(to: CGPoint(x: r.minX + r.width * t, y: y(t)))
        }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Nền trời và đồi: đêm có sao ở giao diện tối, sớm mai ở giao diện sáng.
struct NightSky: View {
    @Environment(\.colorScheme) private var scheme
    /// Widget nhiều chữ nên để sao mờ hơn.
    var stars = 1.0
    /// Độ cao của đồi so với màn hình đầy đủ.
    var hills: CGFloat = 1

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(dark: 0x06101C, light: 0xDDE9F7), Color(dark: 0x081C34, light: 0xEFF4FA), Color(dark: 0x12305A, light: 0xFCEFD9)],
                startPoint: .top, endPoint: .bottom)
            if scheme == .dark { sky }
            Hills(height: 110 * hills, shift: 0.6).fill(Color(dark: 0x17375F, light: 0xD5E2F1).opacity(0.8))
            Hills(height: 64 * hills, shift: 2.4).fill(Color(dark: 0x0E2747, light: 0xC9D9EC))
        }
    }

    private var sky: some View {
        Canvas { ctx, size in
            for i in 1..<46 {
                let x = CGFloat((i * 137) % 389) / 389 * size.width
                let y = CGFloat((i * 211) % 401) / 401 * size.height * 0.62
                let d: CGFloat = i % 7 == 0 ? 2.4 : 1.4
                ctx.fill(
                    Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)),
                    with: .color(.white.opacity((i % 3 == 0 ? 0.6 : 0.3) * stars)))
            }
        }
    }
}

/// Công tắc hai nấc, chạm thì nút trượt ngang.
struct SwitchStyle: ToggleStyle {
    /// Cỡ nhỏ hơn cho widget cỡ vừa, cùng dáng.
    static let small = CGSize(width: 74, height: 30)
    var size = CGSize(width: 88, height: 36)

    /// Công tắc không chữ: xanh lá là đang hỏi, xám là hiện đủ. Giữ dáng bo cong của nút cũ. Vị trí con trượt cũng cho biết trạng thái
    /// khi Màn hình chính bị phủ một màu.
    func makeBody(configuration: Configuration) -> some View {
        ZStack(alignment: configuration.isOn ? .trailing : .leading) {
            Capsule().fill(configuration.isOn ? Color(hex: 0x34C759) : Color(hex: 0x66728A))
            Capsule().fill(.white).frame(width: size.width / 2, height: size.height - 6).padding(3).shadow(color: .black.opacity(0.25), radius: 2, y: 1)
        }
        .frame(width: size.width, height: size.height)
        .contentShape(.rect)
        .animation(.snappy, value: configuration.isOn)
    }
}
