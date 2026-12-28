import SwiftUI
import UIKit
import WidgetKit

/// Ba lựa chọn giao diện trong Cài đặt, mỗi lựa chọn kèm một mảnh trời xem trước.
struct AppearancePicker: View {
    @AppStorage(Appearance.key, store: Appearance.store) private var chosen = Appearance.standard

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Appearance.allCases) { tile($0) }
        }
        .padding(.vertical, 8)
        .onChange(of: chosen) { WidgetCenter.shared.reloadAllTimelines() }
    }

    private func tile(_ a: Appearance) -> some View {
        let on = a == chosen
        return Button { chosen = a } label: {
            VStack(spacing: 8) {
                preview(a).frame(height: 72)
                    .clipShape(.rect(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(on ? Color.gold : .line, lineWidth: on ? 2 : 1))
                HStack(spacing: 4) {
                    if on { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.gold) }
                    Text(a.name).foregroundStyle(on ? Color.cream : .mist).lineLimit(1).minimumScaleFactor(0.8)
                }
                .font(.system(size: 14, weight: .semibold))
            }
            .frame(maxWidth: .infinity).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(a.name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private func preview(_ a: Appearance) -> some View {
        if let scheme = a.scheme {
            sky(scheme)
        } else {
            HStack(spacing: 0) {
                sky(.light)
                sky(.dark)
            }
        }
    }

    private func sky(_ scheme: ColorScheme) -> some View {
        NightSky(stars: 0.8, hills: 0.3)
            .overlay(alignment: .top) {
                Image(systemName: scheme == .dark ? "moon.stars.fill" : "sun.max.fill")
                    .font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.gold).padding(.top, 12)
            }
            .environment(\.colorScheme, scheme)
    }
}

/// Đặt giao diện cho cả cửa sổ, nên tấm Cài đặt, hộp hỏi lại và bàn phím đang mở cũng đổi ngay.
/// `preferredColorScheme` không làm được việc này khi chuyển về Hệ thống lúc một tấm đang mở.
struct WindowStyle: UIViewRepresentable {
    let appearance: Appearance

    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ view: Probe, context: Context) { view.style = UIUserInterfaceStyle(appearance.scheme) }

    final class Probe: UIView {
        var style = UIUserInterfaceStyle.unspecified { didSet { apply() } }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        private func apply() { window?.overrideUserInterfaceStyle = style }
    }
}
