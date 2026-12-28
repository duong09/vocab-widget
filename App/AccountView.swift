import SwiftUI

/// Tài khoản đang dùng: tình trạng đồng bộ, đăng xuất và xóa tài khoản. Phiên hết hạn thì hiện màn đăng nhập.
struct AccountView: View {
    @ObservedObject private var cloud = Cloud.shared
    @State private var leaving = false
    @State private var deleting = false
    /// Đang hỏi mật khẩu để xóa tài khoản email.
    @State var proving = false
    @State private var password = ""

    private var busy: Bool { cloud.status == .working }

    private static let erased = "Tài khoản, tiến độ và các bản sao lưu trên máy chủ bị xóa hẳn, không lấy lại được. Tiến độ trên máy này vẫn còn, nhưng phải có tài khoản mới học tiếp được."

    var body: some View {
        Group {
            if let account = cloud.account { page(account) } else { SignInView() }
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .confirmationDialog("Đăng xuất khỏi máy này?", isPresented: $leaving, titleVisibility: .visible) {
            Button("Đăng xuất, giữ tiến độ trên máy") { Task { await cloud.signOut(clear: false) } }
            Button("Đăng xuất và xóa tiến độ trên máy", role: .destructive) { Task { await cloud.signOut(clear: true) } }
        } message: {
            Text("Bạn phải đăng nhập lại mới học tiếp được. Tiến độ trong tài khoản vẫn còn. Nếu chọn xóa, app sẽ đồng bộ xong rồi mới xóa trên máy.")
        }
        .confirmationDialog("Xóa tài khoản?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Xóa tài khoản", role: .destructive) { Task { await cloud.delete() } }
        } message: {
            Text("\(Self.erased) App sẽ hỏi bạn đăng nhập lại để chắc đúng là bạn.")
        }
        .alert("Xóa tài khoản?", isPresented: $proving) {
            SecureField("Mật khẩu", text: $password).textContentType(.password)
            Button("Xóa tài khoản", role: .destructive, action: eraseWithPassword)
            Button("Hủy", role: .cancel) { password = "" }
        } message: {
            Text("\(Self.erased) Nhập mật khẩu để chắc đúng là bạn.")
        }
        .onDisappear(perform: cloud.clearMessages)
    }

    private func page(_ account: Account) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Tài khoản").font(.title(32)).foregroundStyle(Color.snow)
                VStack(alignment: .leading, spacing: 8) {
                    Text(account.email).font(.system(size: 18, weight: .semibold))
                    Text(account.usesPassword ? "Đăng nhập bằng email" : "Đăng nhập bằng Google").font(.system(size: 14)).foregroundStyle(Color.mist)
                    Text(state).font(.system(size: 16)).foregroundStyle(Color.mist)
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).panel()
                if cloud.unverified { verify(account) }
                if case .failed(let text) = cloud.status { AccountMessage(text: text) }
                AccountMessage(text: cloud.problem)
                AccountMessage(text: cloud.notice, good: true)
                Button(busy ? "Đang kết nối..." : "Đồng bộ ngay") { Task { await cloud.sync(force: true) } }.buttonStyle(GoldButton())
                Text("App tự đồng bộ khi mở, sau khi học và khi bạn rời app, và tự sao lưu mỗi ngày một bản. Widget trên máy khác đổi theo sau khi app ở máy đó được mở.")
                    .font(.system(size: 14)).foregroundStyle(Color.mist)
                Button { leaving = true } label: { Text("Đăng xuất").frame(maxWidth: .infinity) }.buttonStyle(QuietButton())
                Button("Xóa tài khoản", role: .destructive) { if account.usesPassword { proving = true } else { deleting = true } }
                    .font(.system(size: 16, weight: .medium)).foregroundStyle(Color.bad)
                    .frame(maxWidth: .infinity, minHeight: 44).buttonStyle(.plain)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Color.cream)
        .disabled(busy)
        .night()
        .task { await cloud.checkVerified() }
    }

    private func verify(_ account: Account) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Email chưa xác minh", systemImage: "envelope.badge.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.gold)
            Text("Mở thư gửi tới \(account.email) rồi bấm liên kết trong thư. Xem cả thư rác. Bạn vẫn học bình thường.")
                .font(.system(size: 14)).foregroundStyle(Color.mist)
            Button("Gửi lại thư") { Task { await cloud.resendVerification() } }.buttonStyle(QuietButton())
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).panel()
    }

    private var state: String {
        guard let last = cloud.last else { return "Chưa đồng bộ lần nào" }
        let when = last.formatted(.dateTime.hour().minute().day(.twoDigits).month(.twoDigits).locale(Locale(identifier: "vi_VN")))
        return "Đồng bộ lần cuối: \(when)"
    }

    private func eraseWithPassword() {
        let typed = password
        password = ""
        guard !typed.isEmpty else { return }
        Task { await cloud.delete(password: typed) }
    }
}

/// Lời báo lỗi hoặc báo xong. Không có chữ thì không chiếm chỗ.
struct AccountMessage: View {
    let text: String
    var good = false

    var body: some View {
        if !text.isEmpty {
            Label(text, systemImage: good ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 16)).foregroundStyle(good ? Color.good : .gold)
        }
    }
}
