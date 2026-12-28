import SwiftUI

/// Khung kính trong. iOS 26 trở lên dùng Liquid Glass thật, máy cũ hơn dùng kính mờ với cùng hình và màu.
extension View {
    /// `dense` dành cho khung nhiều chữ: kính bớt trong để dễ đọc.
    func glass(_ radius: CGFloat = 32, tint: Color? = nil, dense: Bool = false) -> some View {
        glass(in: RoundedRectangle(cornerRadius: radius, style: .continuous), tint: tint, dense: dense)
    }

    /// `tint` thay lớp phủ mặc định. `edge` là viền nhấn, ví dụ câu đang nói.
    func glass<S: InsettableShape>(in shape: S, tint: Color? = nil, edge: Color? = nil, dense: Bool = false) -> some View {
        modifier(GlassPane(shape: shape, tint: tint, edge: edge, dense: dense))
    }

    /// Cùng dáng kính nhưng chỉ là lớp phủ trong. Dùng cho nút nằm trên kính, vì kính chồng kính bị đục, và cho danh sách dài hàng nghìn dòng,
    /// vì một tấm kính thật không cao tới vậy được.
    func pane<S: InsettableShape>(in shape: S, fill: Color? = nil, edge: Color? = nil, strength: Double = 0.4) -> some View {
        background(fill ?? .frost.opacity(strength), in: shape).overlay { GlassEdge(shape: shape, edge: edge).allowsHitTesting(false) }
    }
}

private struct GlassPane<S: InsettableShape>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let shape: S
    let tint, edge: Color?
    let dense: Bool

    /// Nền sáng cần lớp phủ mỏng hơn nền tối.
    private var veil: Color {
        if let tint { return tint }
        let strength = dense ? 0.46 : 0.24
        return .frost.opacity(scheme == .dark ? strength : strength - 0.04)
    }

    func body(content: Content) -> some View {
        lens(content).overlay { GlassEdge(shape: shape, edge: edge).allowsHitTesting(false) }
    }

    @ViewBuilder private func lens(_ content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.clear.tint(veil), in: shape)
        } else {
            content.background(veil, in: shape).background(.ultraThinMaterial, in: shape)
        }
    }
}

/// Mép kính: bắt sáng ở góc trên trái và góc dưới phải. Nền sáng thêm một nét xanh mảnh, vì viền trắng chìm vào nền nhạt.
private struct GlassEdge<S: InsettableShape>: View {
    @Environment(\.colorScheme) private var scheme
    let shape: S
    let edge: Color?

    var body: some View {
        if let edge {
            shape.strokeBorder(edge, lineWidth: 2)
        } else {
            shape.strokeBorder(shine, lineWidth: 1.5)
            if scheme == .light { shape.strokeBorder(Color.frame, lineWidth: 0.75) }
        }
    }

    private var shine: LinearGradient {
        let low = scheme == .dark ? 0.12 : 0.6
        return LinearGradient(
            stops: [.init(color: .white.opacity(0.9), location: 0), .init(color: .white.opacity(low), location: 0.35),
                    .init(color: .white.opacity(low), location: 0.7), .init(color: .white.opacity(0.55), location: 1)],
            startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Nút phụ bằng kính, cùng cỡ với `QuietButton`.
struct ClearButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.cream)
            .padding(.horizontal, 16).frame(minHeight: 48).contentShape(.capsule)
            .glass(in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
