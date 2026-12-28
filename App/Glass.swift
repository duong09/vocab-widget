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

    private var veil: Color {
        if let tint { return tint }
        return .frost.opacity(scheme == .dark ? (dense ? 0.46 : 0.24) : (dense ? 0.4 : 0.16))
    }

    func body(content: Content) -> some View {
        // Kính nằm ở lớp nền, để đổi giao diện sáng tối không dựng lại nội dung bên trong.
        content.background { lens }.overlay { GlassEdge(shape: shape, edge: edge).allowsHitTesting(false) }
    }

    /// Kính của iOS tự làm sáng phần nằm dưới, nên trên nền sáng nó thành gần trắng đục. Nền sáng vì vậy dùng kính tự vẽ.
    @ViewBuilder private var lens: some View {
        if scheme == .light {
            LightGlass(shape: shape, veil: veil)
        } else if #available(iOS 26.0, *) {
            Color.clear.glassEffect(.clear.tint(veil), in: shape)
        } else {
            shape.fill(.ultraThinMaterial).overlay { shape.fill(veil) }
        }
    }
}

/// Kính trong cho nền sáng: làm mờ nhẹ phía sau, mép trong hắt sáng và bóng đổ chỉ nằm ngoài khung.
private struct LightGlass<S: InsettableShape>: View {
    let shape: S
    let veil: Color

    var body: some View {
        ZStack {
            shape.fill(.white).shadow(color: Color(hex: 0x1E3C78).opacity(0.28), radius: 10, y: 6).mask {
                Rectangle().padding(-40).overlay { shape.blendMode(.destinationOut) }.compositingGroup()
            }
            shape.fill(.ultraThinMaterial).opacity(0.35)
            shape.fill(veil)
            shape.strokeBorder(.white.opacity(0.85), lineWidth: 6).blur(radius: 5).clipShape(shape)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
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
