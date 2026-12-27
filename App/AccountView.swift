import SwiftUI

/// Đăng nhập, xem tình trạng đồng bộ, đăng xuất và xóa tài khoản.
struct AccountView: View {
    @ObservedObject private var cloud = Cloud.shared
    @State private var leaving = false
    @State private var deleting = false

    private var busy: Bool { cloud.status == .working }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Học trên nhiều máy").font(.title(32)).foregroundStyle(.white)
                if let choice = cloud.choice {
                    ask(choice)
                } else if let account = cloud.account {
                    signedIn(account)
                } else {
                    signedOut
                }
                if case .failed(let text) = cloud.status {
                    Label(text, systemImage: "exclamationmark.triangle.fill").font(.system(size: 16)).foregroundStyle(Color.gold)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Color.cream)
        .disabled(busy)
        .night()
        .toolbarBackground(.hidden, for: .navigationBar)
        .confirmationDialog("Đăng xuất khỏi máy này?", isPresented: $leaving, titleVisibility: .visible) {
            Button("Đăng xuất, giữ tiến độ trên máy") { Task { await cloud.signOut(clear: false) } }
            Button("Đăng xuất và xóa tiến độ trên máy", role: .destructive) { Task { await cloud.signOut(clear: true) } }
        } message: {
            Text("Tiến độ trong tài khoản vẫn còn. Nếu chọn xóa, app sẽ đồng bộ xong rồi mới xóa trên máy.")
        }
        .confirmationDialog("Xóa tài khoản?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Xóa tài khoản", role: .destructive) { Task { await cloud.delete() } }
        } message: {
            Text("Tài khoản và tiến độ trên máy chủ bị xóa hẳn, không lấy lại được. Tiến độ trên máy này vẫn còn. App sẽ hỏi bạn đăng nhập lại để chắc đúng là bạn.")
        }
        .onDisappear { if cloud.choice != nil { Task { await cloud.dismissChoice() } } }
    }

    private var signedOut: some View {
        Group {
            Text("Đăng nhập trên từng máy để dùng chung lộ trình, tiến độ và từ của tôi. Mất mạng vẫn học được, có mạng thì app tự đồng bộ.")
                .font(.system(size: 16)).foregroundStyle(Color.mist)
            Button(busy ? "Đang mở Google..." : "Đăng nhập bằng Google") { Task { await cloud.signIn() } }.buttonStyle(GoldButton())
            VStack(alignment: .leading, spacing: 12) {
                fact("Được gửi lên", "Email Google, lộ trình, tiến độ, từ của tôi kèm câu ví dụ, kết quả luyện đề.", icon: "icloud.and.arrow.up.fill")
                fact("Ở lại trên máy", "Bản ghi âm giọng bạn và khóa AI.", icon: "iphone")
                fact("Ai xem được", "Chỉ tài khoản của bạn và người quản lý app. Dữ liệu nằm trên Firebase của Google.", icon: "lock.fill")
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).panel()
            Text("Dành cho người từ 18 tuổi. Bạn xóa tài khoản được bất cứ lúc nào trong mục này.")
                .font(.system(size: 14)).foregroundStyle(Color.mist)
        }
    }

    private func signedIn(_ account: Account) -> some View {
        Group {
            VStack(alignment: .leading, spacing: 8) {
                Text(account.email).font(.system(size: 18, weight: .semibold))
                Text(state).font(.system(size: 16)).foregroundStyle(Color.mist)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).panel()
            Button(busy ? "Đang đồng bộ..." : "Đồng bộ ngay") { Task { await cloud.sync(force: true) } }.buttonStyle(GoldButton())
            Text("App tự đồng bộ khi mở, sau khi học và khi bạn rời app. Widget trên máy khác đổi theo sau khi app ở máy đó được mở.")
                .font(.system(size: 14)).foregroundStyle(Color.mist)
            Button { leaving = true } label: { Text("Đăng xuất").frame(maxWidth: .infinity) }.buttonStyle(QuietButton())
            Button("Xóa tài khoản", role: .destructive) { deleting = true }
                .font(.system(size: 16, weight: .medium)).foregroundStyle(Color.bad)
                .frame(maxWidth: .infinity, minHeight: 44).buttonStyle(.plain)
        }
    }

    private var state: String {
        guard let last = cloud.last else { return "Chưa đồng bộ lần nào" }
        let when = last.formatted(.dateTime.hour().minute().day(.twoDigits).month(.twoDigits).locale(Locale(identifier: "vi_VN")))
        return "Đồng bộ lần cuối: \(when)"
    }

    private func ask(_ choice: Cloud.Choice) -> some View {
        Group {
            Text(choice.account.email).font(.system(size: 18, weight: .semibold))
            Text(choice.foreign
                ? "Tiến độ trên máy này là của một tài khoản khác. Nếu tiếp tục, máy sẽ chuyển sang tiến độ của tài khoản này. Phần của người trước mà chưa đồng bộ sẽ không còn trong app, nên hãy lưu ra tệp trước."
                : "Tài khoản này đã có tiến độ, và máy này cũng có. Nếu cả hai đều là của bạn thì nên gộp lại, không mất cụm nào đã thuộc.")
                .font(.system(size: 16)).foregroundStyle(Color.mist)
            if choice.foreign {
                Button("Chuyển sang tài khoản này") { settle(choice, merge: false) }.buttonStyle(GoldButton())
            } else {
                Button("Gộp lại, đều là của tôi") { settle(choice, merge: true) }.buttonStyle(GoldButton())
                Button { settle(choice, merge: false) } label: { Text("Bỏ phần trên máy, dùng của tài khoản").frame(maxWidth: .infinity) }
                    .buttonStyle(QuietButton())
            }
            Button("Hủy đăng nhập") { Task { await cloud.dismissChoice() } }
                .font(.system(size: 16, weight: .medium)).foregroundStyle(Color.mist)
                .frame(maxWidth: .infinity, minHeight: 44).buttonStyle(.plain)
        }
    }

    private func settle(_ choice: Cloud.Choice, merge: Bool) {
        Task { await cloud.settle(choice, merge: merge) }
    }

    private func fact(_ title: String, _ text: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 18)).foregroundStyle(Color.gold).frame(width: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 16, weight: .semibold))
                Text(text).font(.system(size: 14)).foregroundStyle(Color.mist)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
