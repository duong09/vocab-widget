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
    static let mist = Color(dark: 0xC3CEDF, light: 0x3F4E68)
    static let haze = Color(dark: 0xB4C0D2, light: 0x3F4E68)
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
    /// Lớp kính đặt chữ thẳng lên nền vũ trụ, luôn dùng kèm độ trong.
    static let frost = Color(dark: 0x0A1430, light: 0xFFFFFF)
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

/// Nền vũ trụ: thiên hà ở giao diện tối, bình minh nhìn từ quỹ đạo ở giao diện sáng. Ảnh do tools/sky.mjs vẽ.
struct NightSky: View {
    @Environment(\.colorScheme) private var scheme
    /// Ảnh cả màn hình chỉ có trong app. Widget và các thẻ dùng ảnh nhỏ.
    var full = false
    /// Độ rõ của ảnh trên nền màu. Chỗ nhiều chữ thì để mờ.
    var strength = 0.5

    var body: some View {
        LinearGradient(
            colors: [Color(dark: 0x050A18, light: 0xDDE9F7), Color(dark: 0x081C34, light: 0xEFF4FA), Color(dark: 0x12305A, light: 0xFCEFD9)],
            startPoint: .top, endPoint: .bottom)
        .overlay(alignment: .bottom) {
            Image(decorative: "\(full ? "sky" : "scene")-\(scheme == .dark ? "dark" : "light")")
                .resizable().scaledToFill().opacity(strength)
        }
        .overlay { if full, scheme == .dark { Twinkles() } }
        .clipped()
    }
}

/// Vài ngôi sao sáng chớp chậm, lệch nhịp nhau. Đứng yên khi người dùng bật Giảm chuyển động.
struct Twinkles: View {
    private static let spots: [(x: CGFloat, y: CGFloat)] = [
        (0.12, 0.05), (0.45, 0.035), (0.83, 0.075), (0.62, 0.13), (0.93, 0.29), (0.04, 0.39), (0.95, 0.55), (0.03, 0.62),
        (0.5, 0.455), (0.97, 0.76), (0.3, 0.77), (0.7, 0.755), (0.22, 0.12), (0.97, 0.42), (0.55, 0.79), (0.02, 0.52),
    ]

    var body: some View {
        GeometryReader { g in
            ForEach(Self.spots.indices, id: \.self) { i in
                Star(size: i.isMultiple(of: 3) ? 13 : 7, beat: 1.6 + Double(i * 5 % 7) * 0.35, wait: Double(i * 3 % 8) * 0.3)
                    .position(x: g.size.width * Self.spots[i].x, y: g.size.height * Self.spots[i].y)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private struct Star: View {
        @Environment(\.accessibilityReduceMotion) private var still
        let size: CGFloat
        let beat: Double
        let wait: Double
        @State private var dimmed = false

        var body: some View {
            Spark().fill(Color(hex: 0xFFFAEE)).frame(width: size, height: size)
                .background {
                    RadialGradient(colors: [Color(hex: 0xCFE0FF).opacity(0.3), .clear], center: .center, startRadius: 0, endRadius: size)
                        .frame(width: size * 2, height: size * 2)
                }
                .opacity(still ? 0.7 : dimmed ? 0.3 : 1)
                .animation(still ? nil : .easeInOut(duration: beat).delay(wait).repeatForever(autoreverses: true), value: dimmed)
                .onAppear { dimmed = true }
        }
    }
}

/// Ngôi sao bốn cánh.
struct Spark: Shape {
    func path(in r: CGRect) -> Path {
        let long = min(r.width, r.height) / 2
        var p = Path()
        for i in 0..<8 {
            let turn = CGFloat(i) * .pi / 4
            let reach = i.isMultiple(of: 2) ? long : long * 0.16
            let tip = CGPoint(x: r.midX + cos(turn) * reach, y: r.midY + sin(turn) * reach)
            if i == 0 { p.move(to: tip) } else { p.addLine(to: tip) }
        }
        p.closeSubpath()
        return p
    }
}

/// Nền của khung to ở Màn hình khóa. iOS có thể không mở khung nếu ảnh nền lớn hơn khung, nên chỗ này vẽ bằng hình đơn giản.
struct BoardSky: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x06101C), Color(hex: 0x081C34), Color(hex: 0x12305A)], startPoint: .top, endPoint: .bottom)
            stars
            Hills(height: 110, shift: 0.6).fill(Color(hex: 0x17375F).opacity(0.8))
            Hills(height: 64, shift: 2.4).fill(Color(hex: 0x0E2747))
        }
    }

    private var stars: some View {
        Canvas { ctx, size in
            for i in 1..<46 {
                let x = CGFloat((i * 137) % 389) / 389 * size.width
                let y = CGFloat((i * 211) % 401) / 401 * size.height * 0.62
                let d: CGFloat = i % 7 == 0 ? 2.4 : 1.4
                ctx.fill(
                    Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)),
                    with: .color(.white.opacity((i % 3 == 0 ? 0.6 : 0.3) * 0.35)))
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
