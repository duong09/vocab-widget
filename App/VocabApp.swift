import SwiftUI
import UserNotifications
import WidgetKit

@MainActor
final class Model: ObservableObject {
    @Published var today = Today()
    /// Cụm mở từ widget.
    @Published var opened: Card?
    /// Vừa lập lộ trình lần đầu, cần mở phần tóm tắt.
    @Published var welcome = false
    @Published var settings = false
    /// Cụm bấm từ widget khi Cài đặt đang mở, hiện sau khi Cài đặt đóng.
    private var waiting: Card?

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
        Task {
            await Board.refresh(start: true)
            await Quiz.shared.refresh()
        }
    }

    /// Mở cụm từ widget. iOS chỉ hiện một tấm một lúc nên phải đóng Cài đặt trước.
    func open(_ card: Card?) {
        guard settings else {
            opened = card
            return
        }
        waiting = card
        settings = false
    }

    func settingsClosed() {
        opened = waiting
        waiting = nil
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
    @AppStorage(Appearance.key, store: Appearance.store) private var appearance = Appearance.standard
    @Environment(\.scenePhase) private var phase

    init() {
        Board.changed = {
            await Board.refresh(start: true)
            await Quiz.shared.refresh()
        }
        UNUserNotificationCenter.current().delegate = QuizDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            root
                .environmentObject(model)
                .background { WindowStyle(appearance: appearance) }
                .tint(.gold)
                .onOpenURL { url in
                    guard !Cloud.shared.locked, url.host() == "card" else { return }
                    model.open(model.card(url.lastPathComponent))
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
                        // Câu tới giờ lúc app đang mở thì iOS không hiện, nên hẹn lại khi rời app.
                        Task { await Quiz.shared.refresh() }
                        Cloud.shared.leaving()
                        Task { await Narrator.shared.rest() }
                    }
                    guard now == .active else { return }
                    model.reload()
                    WidgetCenter.shared.reloadAllTimelines()
                    Task {
                        await Board.refresh(start: true)
                        await Quiz.shared.refresh(opened: true)
                    }
                    Task { await Cloud.shared.sync() }
                    Painter.shared.fill(model.library())
                }
        }
        .backgroundTask(.appRefresh(Board.task)) {
            await Board.refresh(start: false)
            await Quiz.shared.refresh()
        }
    }

    @ViewBuilder private var root: some View {
        #if DEBUG
        if let shot = Shots.name {
            Shots.view(shot, model: model)
        } else {
            Gate()
        }
        #else
        Gate()
        #endif
    }
}

/// Chọn màn gốc: đăng nhập, lập lộ trình, rồi mới tới các thẻ.
struct Gate: View {
    @EnvironmentObject private var model: Model
    @ObservedObject private var cloud = Cloud.shared

    var body: some View {
        Group {
            if cloud.locked {
                SignInView()
            } else if model.today.onboarded {
                Tabs()
            } else {
                PathSetup()
            }
        }
        // Các thẻ biến mất thì tấm đang mở trên đó cũng phải đóng, để lần sau không tự hiện lại.
        .onChange(of: cloud.locked || !model.today.onboarded) { _, away in
            guard away else { return }
            model.settings = false
            model.opened = nil
        }
    }
}

struct Tabs: View {
    @EnvironmentObject private var model: Model
    @State var tab = 0
    var repick = false
    /// Phần mở sẵn trong thẻ Luyện tập.
    var part = 0

    var body: some View {
        TabView(selection: $tab) {
            TodayView(repick: repick).tabItem { Label("Hôm nay", systemImage: "sun.horizon.fill") }.tag(0)
            LibraryView().tabItem { Label("Kho cụm từ", systemImage: "books.vertical.fill") }.tag(1)
            WidgetTab().tabItem { Label("Widget", systemImage: "square.grid.2x2.fill") }.tag(2)
            PracticeView(part: part).tabItem { Label("Luyện tập", systemImage: "moon.stars.fill") }.tag(3)
        }
        .sheet(isPresented: $model.settings, onDismiss: model.settingsClosed) { SettingsView() }
        .sheet(item: $model.opened) { CardSheet(card: $0) }
        .fullScreenCover(isPresented: $model.welcome, onDismiss: model.reload) { PathView(fresh: true) }
    }
}

// MARK: - Thành phần dùng chung

/// Bánh răng ở góc trên bên phải của mọi thẻ.
struct SettingsButton: View {
    @EnvironmentObject private var model: Model

    var body: some View {
        Button { model.settings = true } label: {
            Image(systemName: "gearshape.fill").font(.system(size: 20, weight: .semibold)).foregroundStyle(Color.gold)
                .frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityLabel("Cài đặt")
    }
}

/// Đầu trang đứng yên của một thẻ: tên, phần thêm nếu có, rồi bánh răng.
struct TabHeader<Extra: View>: View {
    let title: String
    @ViewBuilder let extra: Extra

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.title(32)).foregroundStyle(Color.snow)
            Spacer(minLength: 0)
            extra
            SettingsButton()
        }
        .padding(.leading, 20).padding(.trailing, 12).padding(.vertical, 8)
    }
}

extension TabHeader where Extra == EmptyView {
    init(title: String) { self.init(title: title) { EmptyView() } }
}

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
            .pane(in: Capsule())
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
            .pane(in: Capsule(), fill: on ? .glow : nil, edge: on ? .rim : nil)
    }
}

extension View {
    /// Thẻ kính của app. `dense` cho thẻ nhiều chữ.
    func panel(dense: Bool = false) -> some View { glass(28, dense: dense) }

    /// Nền vũ trụ cả màn hình. Màn nhiều chữ để mờ, tab Hôm nay để rõ.
    func night(_ strength: Double = 0.55) -> some View {
        background { NightSky(full: true, strength: strength).ignoresSafeArea() }
    }

    /// Lót kính cho dòng chữ nhỏ nằm thẳng trên nền.
    func frosted() -> some View {
        padding(.horizontal, 12).padding(.vertical, 8).pane(in: RoundedRectangle(cornerRadius: 16), strength: 0.5)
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
