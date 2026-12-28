import SwiftUI

/// Đăng nhập hoặc tạo tài khoản. Là màn đầu tiên khi chưa có tài khoản, và mở lại khi phiên hết hạn.
struct SignInView: View {
    private enum Box { case email, password }

    private static let shortest = 8

    @EnvironmentObject private var model: Model
    @ObservedObject private var cloud = Cloud.shared
    @State private var creating: Bool
    @State private var email: String
    @State private var password = ""
    @State private var shown = false
    @State private var saving = false
    @FocusState private var focus: Box?

    /// Người từng đăng nhập trên máy này thì mở sẵn phần Đăng nhập.
    init(creating: Bool? = nil, email: String = "") {
        _creating = State(initialValue: creating ?? !Cloud.shared.returning)
        _email = State(initialValue: email)
    }

    private var busy: Bool { cloud.status == .working }
    private var address: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var ready: Bool { address.contains("@") && password.count >= (creating ? Self.shortest : 1) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let choice = cloud.choice { ask(choice) } else { form }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(Color.cream)
        .disabled(busy)
        .night()
        .toolbarBackground(.hidden, for: .navigationBar)
        .sheet(isPresented: $saving) { NavigationStack { BackupView() } }
        .onChange(of: creating) {
            password = ""
            cloud.clearMessages()
        }
        .onDisappear {
            password = ""
            cloud.clearMessages()
            if cloud.choice != nil { Task { await cloud.dismissChoice() } }
        }
    }

    // MARK: Đăng nhập và tạo tài khoản

    @ViewBuilder private var form: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(creating ? "Tạo tài khoản" : "Đăng nhập").font(.title(32)).foregroundStyle(.white)
                Text("Để giữ tiến độ và học trên nhiều máy.").font(.system(size: 16)).foregroundStyle(Color.mist)
            }
            Spacer(minLength: 0)
            Moon(size: 56).padding(8)
        }
        if let kept { note(kept) }
        Segments(names: ["Tạo tài khoản", "Đăng nhập"], at: Binding { creating ? 0 : 1 } set: { creating = $0 == 0 })
        Button { Task { await cloud.signIn() } } label: { Text("Tiếp tục với Google").frame(maxWidth: .infinity) }.buttonStyle(QuietButton())
        HStack(spacing: 12) {
            Rectangle().fill(Color.line).frame(height: 1)
            Text("hoặc dùng email").font(.system(size: 14)).foregroundStyle(Color.mist).fixedSize()
            Rectangle().fill(Color.line).frame(height: 1)
        }
        .accessibilityElement(children: .combine)
        emailBox
        passwordBox
        AccountMessage(text: cloud.problem)
        AccountMessage(text: cloud.notice, good: true)
        Button(busy ? "Đang kết nối..." : creating ? "Tạo tài khoản" : "Đăng nhập", action: submit).buttonStyle(GoldButton()).disabled(!ready)
        if !creating {
            Button("Quên mật khẩu?") { Task { await cloud.resetPassword(address) } }
                .font(.system(size: 16, weight: .medium)).foregroundStyle(address.contains("@") ? Color.gold : .mist)
                .frame(maxWidth: .infinity, minHeight: 44).buttonStyle(.plain).disabled(!address.contains("@"))
                .accessibilityHint("Nhập email trước, app sẽ gửi thư đặt lại mật khẩu")
        }
        facts
        Text("Dành cho người từ 18 tuổi. Bạn xóa tài khoản được bất cứ lúc nào trong Cài đặt, mục Tài khoản.")
            .font(.system(size: 14)).foregroundStyle(Color.mist)
    }

    /// Tiến độ đang có trên máy sẽ ra sao sau khi đăng nhập.
    private var kept: String? {
        if cloud.expired { return "Phiên đăng nhập đã hết hạn. Đăng nhập lại để tiếp tục đồng bộ." }
        guard model.today.onboarded else { return nil }
        return cloud.returning
            ? "Tiến độ trên máy này vẫn còn. Đăng nhập lại tài khoản cũ để học tiếp."
            : "Tiến độ trên máy này vẫn còn và sẽ được đưa vào tài khoản của bạn."
    }

    private func note(_ text: String) -> some View {
        Label(text, systemImage: "iphone").font(.system(size: 16))
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).panel()
    }

    private var emailBox: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Email").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mist)
            TextField("", text: $email)
                .textContentType(.username).keyboardType(.emailAddress)
                .focused($focus, equals: .email).submitLabel(.next).onSubmit { focus = .password }
                .accessibilityLabel("Email")
                .modifier(InputBox())
        }
    }

    private var passwordBox: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(creating ? "Mật khẩu, từ \(Self.shortest) ký tự" : "Mật khẩu").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mist)
            HStack(spacing: 0) {
                Group {
                    if shown { TextField("", text: $password) } else { SecureField("", text: $password) }
                }
                .textContentType(creating ? .newPassword : .password)
                .focused($focus, equals: .password).submitLabel(.go).onSubmit(submit)
                .accessibilityLabel("Mật khẩu")
                Button {
                    shown.toggle()
                    focus = .password
                } label: {
                    Image(systemName: shown ? "eye.slash.fill" : "eye.fill").font(.system(size: 16)).foregroundStyle(Color.mist)
                        .frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityLabel(shown ? "Ẩn mật khẩu" : "Hiện mật khẩu")
            }
            .modifier(InputBox(trailing: 4))
        }
    }

    private func submit() {
        guard ready, !busy else { return }
        focus = nil
        Task {
            if creating {
                await cloud.signUp(email: address, password: password)
            } else {
                await cloud.signIn(email: address, password: password)
            }
            // Sai thì giữ lại để sửa, xong thì xóa khỏi ô nhập.
            if cloud.problem.isEmpty { password = "" }
        }
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 12) {
            fact("Được gửi lên", "Email, lộ trình, tiến độ, từ của tôi kèm câu ví dụ, kết quả luyện đề, các bản sao lưu. Mật khẩu chỉ gửi tới Firebase để đăng nhập, app không lưu.", icon: "icloud.and.arrow.up.fill")
            fact("Ở lại trên máy", "Bản ghi âm giọng bạn và khóa AI.", icon: "iphone")
            fact("Ai xem được", "Chỉ tài khoản của bạn và người quản lý app. Dữ liệu nằm trên Firebase của Google.", icon: "lock.fill")
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).panel()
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

    // MARK: Chọn cách ghép tiến độ

    @ViewBuilder private func ask(_ choice: Cloud.Choice) -> some View {
        Text("Tiến độ trên máy này").font(.title(32)).foregroundStyle(.white)
        Text(choice.account.email).font(.system(size: 18, weight: .semibold))
        Text(choice.foreign
            ? "Tiến độ trên máy này là của một tài khoản khác. Nếu tiếp tục, máy sẽ chuyển sang tiến độ của tài khoản này. Phần của người trước mà chưa đồng bộ sẽ không còn trong app, nên hãy lưu ra tệp trước."
            : "Tài khoản này đã có tiến độ, và máy này cũng có. Nếu cả hai đều là của bạn thì nên gộp lại, không mất cụm nào đã thuộc.")
            .font(.system(size: 16)).foregroundStyle(Color.mist)
        if choice.foreign {
            Button("Chuyển sang tài khoản này") { settle(choice, merge: false) }.buttonStyle(GoldButton())
            Button { saving = true } label: { Text("Lưu tiến độ ra tệp trước").frame(maxWidth: .infinity) }.buttonStyle(QuietButton())
        } else {
            Button("Gộp lại, đều là của tôi") { settle(choice, merge: true) }.buttonStyle(GoldButton())
            Button { settle(choice, merge: false) } label: { Text("Bỏ phần trên máy, dùng của tài khoản").frame(maxWidth: .infinity) }
                .buttonStyle(QuietButton())
        }
        Button("Hủy đăng nhập") { Task { await cloud.dismissChoice() } }
            .font(.system(size: 16, weight: .medium)).foregroundStyle(Color.mist)
            .frame(maxWidth: .infinity, minHeight: 44).buttonStyle(.plain)
    }

    private func settle(_ choice: Cloud.Choice, merge: Bool) {
        Task { await cloud.settle(choice, merge: merge) }
    }
}

/// Khung của ô nhập email và mật khẩu.
private struct InputBox: ViewModifier {
    var trailing: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .font(.system(size: 18)).textInputAutocapitalization(.never).autocorrectionDisabled()
            .padding(.leading, 16).padding(.trailing, trailing).frame(minHeight: 52)
            .background(Color(hex: 0x112B4B), in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color(hex: 0x46638D), lineWidth: 1.5))
    }
}
