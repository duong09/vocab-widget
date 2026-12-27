import SwiftUI

/// Lý do học. Mã phải khớp với `PURPOSES` trong lõi.
enum Purpose: String, CaseIterable, Identifiable {
    case ielts, toeic, vstep, work, life, read, kid

    var id: String { rawValue }
    var isExam: Bool { [.ielts, .toeic, .vstep].contains(self) }

    var name: String {
        switch self {
        case .ielts: "Thi IELTS"
        case .toeic: "Thi TOEIC"
        case .vstep: "Thi VSTEP"
        case .work: "Đi làm"
        case .life: "Giao tiếp hằng ngày"
        case .read: "Đọc báo, đọc tài liệu"
        case .kid: "Nói chuyện với con"
        }
    }

    var icon: String {
        switch self {
        case .ielts, .toeic, .vstep: "graduationcap.fill"
        case .work: "briefcase.fill"
        case .life: "bubble.left.and.bubble.right.fill"
        case .read: "newspaper.fill"
        case .kid: "figure.and.child.holdinghands"
        }
    }
}

/// Một lựa chọn trong danh sách chọn một.
private struct ChoiceRow<Lead: View>: View {
    let text: String
    let on: Bool
    let pick: () -> Void
    @ViewBuilder let lead: Lead

    var body: some View {
        Button(action: pick) {
            HStack(spacing: 12) {
                lead.foregroundStyle(Color.gold)
                    .frame(width: 48, height: 36)
                    .background(Color(hex: 0x10192A), in: .rect(cornerRadius: 12))
                Text(text).font(.system(size: 16, weight: .semibold)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 22))
                    .foregroundStyle(on ? Color.gold : .mist)
            }
            .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 56)
            .background(Color(hex: 0x182536), in: .rect(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(on ? Color.gold : Color(hex: 0x3B4A60), lineWidth: 1.5))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Hỏi mục đích, thời gian và trình độ rồi lập lộ trình. Dùng cho lần đầu mở app và khi sửa lộ trình.
struct PathSetup: View {
    private static let choices = [5, 10, 15, 20]
    private static let last = 2

    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State var page = 0
    @State var purpose: Purpose?
    @State private var minutes = 10
    @State var hasExam = false
    @State private var exam = Calendar.current.date(byAdding: .month, value: 3, to: .now) ?? .now
    @State private var level = "B1"
    @State private var restoring = false
    @State private var joining = false

    private var first: Bool { !model.today.onboarded }

    var body: some View {
        VStack(spacing: 16) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch page {
                    case 0: purposePage
                    case 1: timePage
                    default: levelPage
                    }
                }
            }
            .scrollIndicators(.hidden)
            Button(page < Self.last ? "Tiếp tục" : "Lập lộ trình") {
                if page < Self.last { page += 1 } else { save() }
            }
            .buttonStyle(GoldButton()).disabled(purpose == nil)
            if first, page == 0 {
                HStack(spacing: 24) {
                    if Cloud.shared.available { Button("Tôi đã có tài khoản") { joining = true } }
                    Button("Tôi có tệp sao lưu") { restoring = true }
                }
                .font(.system(size: 16, weight: .medium)).foregroundStyle(Color.mist)
                .frame(minHeight: 44).buttonStyle(.plain)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.cream)
        .night()
        .onAppear(perform: fill)
        .sheet(isPresented: $restoring) { NavigationStack { BackupView() } }
        .sheet(isPresented: $joining) { NavigationStack { AccountView() } }
    }

    private var header: some View {
        HStack(spacing: 8) {
            if page > 0 || !first {
                Button { if page > 0 { page -= 1 } else { dismiss() } } label: {
                    Image(systemName: page > 0 ? "chevron.left" : "xmark").font(.system(size: 18, weight: .semibold))
                        .frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityLabel(page > 0 ? "Quay lại" : "Thoát")
            }
            ForEach(0...Self.last, id: \.self) { i in
                Capsule().fill(i <= page ? Color.gold : Color(hex: 0x2A3850)).frame(height: 6)
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Bước \(page + 1) trên \(Self.last + 1)")
    }

    private func heading(_ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.title(28)).foregroundStyle(.white)
            Text(note).font(.system(size: 16)).foregroundStyle(Color.mist)
        }
        .fixedSize(horizontal: false, vertical: true).padding(.bottom, 12)
    }

    @ViewBuilder private var purposePage: some View {
        heading("Bạn học để làm gì?", "Chọn một mục đích chính. Các chủ đề khác vẫn thêm được sau.")
        ForEach(Purpose.allCases) { p in
            ChoiceRow(text: p.name, on: p == purpose) { purpose = p } lead: {
                Image(systemName: p.icon).font(.system(size: 16, weight: .semibold))
            }
        }
    }

    @ViewBuilder private var timePage: some View {
        heading("Mỗi ngày bạn học\nbao lâu?", "Gồm cả học cụm mới và ôn cụm cũ. Nên chọn mức bạn giữ được mỗi ngày.")
        ForEach(Self.choices, id: \.self) { n in
            ChoiceRow(text: "\(n) phút", on: n == minutes) { minutes = n } lead: {
                Text("\(n)").font(.system(size: 16, weight: .bold))
            }
        }
        if purpose?.isExam == true {
            VStack(alignment: .leading, spacing: 12) {
                Toggle("Tôi đã có ngày thi", isOn: $hasExam).font(.system(size: 16, weight: .semibold)).tint(Color(hex: 0xE19537))
                if hasExam {
                    DatePicker("Ngày thi", selection: $exam, in: Self.tomorrow..., displayedComponents: .date)
                        .font(.system(size: 16)).environment(\.locale, Locale(identifier: "vi_VN"))
                }
            }
            .padding(16).panel().padding(.top, 12)
        }
    }

    @ViewBuilder private var levelPage: some View {
        heading("Trình độ của bạn\nở mức nào?", "Chưa chắc thì chọn mức thấp hơn. Bước sau bạn có thể đo vốn từ để app chọn từ sát hơn.")
        ForEach(levels, id: \.0) { code, name in
            ChoiceRow(text: name, on: code == level) { level = code } lead: {
                Text(code).font(.system(size: 14, weight: .bold))
            }
        }
    }

    private static var tomorrow: Date {
        let c = Calendar.current
        return c.date(byAdding: .day, value: 1, to: c.startOfDay(for: .now)) ?? .now
    }

    /// Mở lại để sửa thì điền sẵn lộ trình đang có.
    private func fill() {
        guard model.today.onboarded else { return }
        level = model.today.level
        guard let p = model.today.path else { return }
        purpose = purpose ?? Purpose(rawValue: p.purpose)
        minutes = p.minutes
        if let days = p.examIn, let date = Calendar.current.date(byAdding: .day, value: days, to: .now) {
            hasExam = true
            exam = date
        }
    }

    private func save() {
        guard let purpose else { return }
        let c = Calendar.current
        let days = c.dateComponents([.day], from: c.startOfDay(for: .now), to: c.startOfDay(for: exam)).day ?? 0
        let examIn = purpose.isExam && hasExam ? days : 0
        // Lần đầu thì màn này biến mất ngay khi có lộ trình, nên màn chính mở phần tóm tắt.
        if first { model.welcome = true }
        let editing = model.today.path != nil
        model.change("path", ["purpose": purpose.rawValue, "minutes": minutes, "examIn": examIn, "level": level])
        // Lập lần đầu từ màn Hôm nay thì màn đó tự đổi sang phần tóm tắt, nên không đóng.
        if editing { dismiss() }
    }
}

/// Lộ trình của tôi: hôm nay học gì, vì sao, và khi nào xong.
struct PathView: View {
    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    /// Vừa lập xong lần đầu.
    var fresh = false
    @State private var editing = false
    @State private var measuring = false

    var body: some View {
        VStack(spacing: 16) {
            TopBar(title: "Lộ trình của tôi") { dismiss() }
            if let p = model.today.path {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        summary(p)
                        if let days = p.examIn { exam(p, days) }
                        progress(p)
                        if model.today.vocab == nil { measure }
                    }
                }
                .scrollIndicators(.hidden)
                Button(fresh ? "Bắt đầu học" : "Sửa lộ trình") { if fresh { dismiss() } else { editing = true } }
                    .buttonStyle(GoldButton())
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.cream)
        .night()
        .fullScreenCover(isPresented: $editing, onDismiss: model.reload) { PathSetup() }
        .fullScreenCover(isPresented: $measuring, onDismiss: model.reload) { VocabTestView() }
    }

    private func summary(_ p: PathPlan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let purpose = Purpose(rawValue: p.purpose) {
                Label(purpose.name, systemImage: purpose.icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.gold)
            }
            Text("Hôm nay \(p.daily) cụm mới").font(.title(32)).foregroundStyle(.white)
            Text(p.due == 0 ? "Không có cụm nào đến hạn ôn." : "Và ôn \(p.due) cụm đến hạn.").font(.system(size: 16))
            Text(p.daily == p.planned ? p.reason : "Bạn đã tự đổi mục tiêu hôm nay. Từ mai app lại theo lộ trình.")
                .font(.system(size: 16)).foregroundStyle(Color.mist)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24).frame(maxWidth: .infinity, alignment: .leading)
        .background { NightSky(stars: 0.5).clipShape(.rect(cornerRadius: 32)) }
        .overlay(RoundedRectangle(cornerRadius: 32).strokeBorder(Color(hex: 0x3A5E94), lineWidth: 1.5))
    }

    private func exam(_ p: PathPlan, _ days: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Còn \(days) ngày tới kỳ thi", systemImage: p.enough ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 16, weight: .semibold)).foregroundStyle(p.enough ? Color.good : .gold)
            Text(p.enough
                ? "Với nhịp này bạn học kịp các cụm luyện thi trong kho trước ngày thi."
                : "Với nhịp này bạn chưa học kịp hết các cụm luyện thi trong kho. App đang tăng phần luyện thi. Muốn học được nhiều hơn, bạn tăng số phút mỗi ngày.")
                .font(.system(size: 16)).foregroundStyle(Color.mist)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).panel()
    }

    private func progress(_ p: PathPlan) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Cụm theo mục đích chính").font(.system(size: 16, weight: .semibold))
                ProgressView(value: Double(p.total - p.left), total: Double(max(p.total, 1))).tint(.gold)
                Text(p.left == 0 ? "Bạn đã học hết \(p.total) cụm trong kho." : "Đã học \(p.total - p.left) trên \(p.total) cụm. Dự kiến xong ngày \(finish(p)).")
                    .font(.system(size: 14)).foregroundStyle(Color.mist)
            }
            Divider().overlay(Color.line)
            line("Tổng số cụm đã thuộc", "\(p.known)")
            line("Nhớ từ 1 tuần trở lên", "\(p.lasting)")
            line("Nhớ khi ôn, 2 tuần qua", p.recall.map { "\($0)%" } ?? "Chưa đủ dữ liệu")
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).panel()
    }

    private func line(_ name: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(name).font(.system(size: 16))
            Spacer(minLength: 0)
            Text(value).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.gold)
        }
        .accessibilityElement(children: .combine)
    }

    private var measure: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Đo vốn từ để lộ trình sát hơn").font(.system(size: 16, weight: .semibold))
            Text("Khoảng 3 phút. App tìm từ thông dụng bạn còn thiếu và xen vào mỗi ngày.").font(.system(size: 16)).foregroundStyle(Color.mist)
            Button("Đo vốn từ") { measuring = true }.buttonStyle(QuietButton())
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).panel()
    }

    private func finish(_ p: PathPlan) -> String {
        let date = Calendar.current.date(byAdding: .day, value: p.finishIn, to: .now) ?? .now
        return date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year().locale(Locale(identifier: "vi_VN")))
    }
}
