import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255, blue: Double(hex & 0xff) / 255)
    }

    static let night = Color(hex: 0x081C34)
    static let deep = Color(hex: 0x0A1830)
    static let panel = Color(hex: 0x11263F)
    static let chip = Color(hex: 0x1A2F50)
    static let line = Color(hex: 0x35527A)
    static let gold = Color(hex: 0xF5BA6E)
    static let ink = Color(hex: 0x14213A)
    static let cream = Color(hex: 0xF7F1E6)
    static let mist = Color(hex: 0xC3CEDF)
    static let good = Color(hex: 0x8FDCA4)
    static let bad = Color(hex: 0xF79AA0)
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
        func y(_ t: CGFloat) -> CGFloat { top + 14 * sin(shift + t * 5) + 7 * sin(shift * 2 + t * 11) }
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

/// Nền trời đêm có sao và đồi.
struct NightSky: View {
    /// Widget nhiều chữ nên để sao mờ hơn.
    var stars = 1.0

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x06101C), .night, Color(hex: 0x12305A)], startPoint: .top, endPoint: .bottom)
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
            Hills(height: 110, shift: 0.6).fill(Color(hex: 0x17375F).opacity(0.8))
            Hills(height: 64, shift: 2.4).fill(Color(hex: 0x0E2747))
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
