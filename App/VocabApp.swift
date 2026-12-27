import SwiftUI
import WidgetKit

@MainActor
final class Model: ObservableObject {
    @Published var today = Today()
    /// Cụm mở từ widget.
    @Published var opened: Card?
    /// Vừa lập lộ trình lần đầu, cần mở phần tóm tắt.
    @Published var welcome = false

    init() {
        #if DEBUG
        Shots.prepare()
        #endif
        reload()
        Cloud.shared.changed = { [weak self] in self?.refresh() }
    }

    func reload() {
        if let t: Today = Core.call("today") { today = t }
    }

    /// Chạy một lệnh có đổi dữ liệu, rồi làm mới app và widget.
    func change(_ op: String, _ args: [String: Any] = [:]) {
        Core.run(op, args)
        refresh()
        Cloud.shared.later()
    }

    /// Làm mới app và widget sau khi dữ liệu đổi.
    func refresh() {
        reload()
        WidgetCenter.shared.reloadAllTimelines()
        Task { await Board.refresh(start: true) }
    }

    func card(_ id: String) -> Card? {
        library().first { $0.id == id }
    }

    func library() -> [Card] {
        struct Library: Decodable { let cards: [Card] }
        let l: Library? = Core.call("library")
        return l?.cards ?? []
    }

}

@main
struct VocabApp: App {
    @StateObject private var model = Model()
    @Environment(\.scenePhase) private var phase

    init() {
        Board.changed = { await Board.refresh(start: true) }
    }

    var body: some Scene {
        WindowGroup {
            root
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .tint(.gold)
                .onOpenURL { url in
                    if url.host() == "card" { model.opened = model.card(url.lastPathComponent) }
                }
                .onReceive(NotificationCenter.default.publisher(for: .vocabChanged)) { _ in
                    model.reload()
                    Cloud.shared.later()
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                    Task { await Narrator.shared.rest() }
                }
                .onChange(of: phase) { _, now in
                    if now == .background {
                        Cloud.shared.leaving()
                        Task { await Narrator.shared.rest() }
                    }
                    guard now == .active else { return }
                    model.reload()
                    WidgetCenter.shared.reloadAllTimelines()
                    Task { await Board.refresh(start: true) }
                    Task { await Cloud.shared.sync() }
                }
        }
        .backgroundTask(.appRefresh(Board.task)) { await Board.refresh(start: false) }
    }

    @ViewBuilder private var root: some View {
        #if DEBUG
        if let shot = Shots.name {
            Shots.view(shot, model: model)
        } else {
            main
        }
        #else
        main
        #endif
    }

    @ViewBuilder private var main: some View {
        if model.today.onboarded { Tabs() } else { PathSetup() }
    }
}

struct Tabs: View {
    @EnvironmentObject private var model: Model
    @State var tab = 0
    var repick = false
    var exams = false

    var body: some View {
        TabView(selection: $tab) {
            TodayView(repick: repick).tabItem { Label("Hôm nay", systemImage: "sun.horizon.fill") }.tag(0)
            LibraryView().tabItem { Label("Kho cụm từ", systemImage: "books.vertical.fill") }.tag(1)
            WidgetTab().tabItem { Label("Widget", systemImage: "square.grid.2x2.fill") }.tag(2)
            PracticeView(exams: exams).tabItem { Label("Luyện tập", systemImage: "moon.stars.fill") }.tag(4)
            SettingsView().tabItem { Label("Cài đặt", systemImage: "gearshape.fill") }.tag(3)
        }
        .sheet(item: $model.opened) { CardSheet(card: $0) }
        .fullScreenCover(isPresented: $model.welcome, onDismiss: model.reload) { PathView(fresh: true) }
    }
}

// MARK: - Thành phần dùng chung

struct GoldButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .bold)).foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity).frame(height: 60)
            .background(
                LinearGradient(colors: [Color(hex: 0xF2B769), Color(hex: 0xE19537)], startPoint: .leading, endPoint: .trailing),
                in: .rect(cornerRadius: 20))
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.8 : 1)
    }
}

struct QuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.cream)
            .padding(.horizontal, 16).frame(minHeight: 48)
            .background(Color(hex: 0x14253F), in: .capsule)
            .overlay(Capsule().strokeBorder(Color(hex: 0x46638D), lineWidth: 1.5))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct Chip: View {
    let text: String
    let on: Bool

    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .semibold)).foregroundStyle(on ? Color.ink : .cream)
            .padding(.horizontal, 14).frame(height: 44)
            .background(on ? Color.gold : Color(hex: 0x14253F), in: .capsule)
            .overlay(Capsule().strokeBorder(on ? Color(hex: 0xF9CB6D) : Color(hex: 0x46638D), lineWidth: 1.5))
    }
}

extension View {
    func panel() -> some View {
        background(Color.panel, in: .rect(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.line, lineWidth: 1))
    }

    func night() -> some View {
        background { NightSky().ignoresSafeArea() }
    }
}

/// Xếp các nút thành nhiều hàng.
struct Flow: Layout {
    var gap: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(width: proposal.width ?? 320, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, p) in zip(subviews, place(width: bounds.width, subviews).points) {
            view.place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: .unspecified)
        }
    }

    private func place(width: CGFloat, _ views: Subviews) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for v in views {
            let s = v.sizeThatFits(.unspecified)
            if x > 0, x + s.width > width {
                x = 0
                y += row + gap
                row = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += s.width + gap
            row = max(row, s.height)
        }
        return (points, CGSize(width: width, height: y + row))
    }
}
