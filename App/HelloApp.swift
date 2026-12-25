import SwiftUI

// Spike IDEA-002: app chỉ để chứa widget.
@main
struct HelloApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 12) {
                Text("App đã chạy")
                    .font(.title.bold())
                Text("Thêm widget \"Từ vựng\" vào Màn hình khóa và Màn hình chính. Từ sẽ đổi mỗi 5 phút.")
                    .multilineTextAlignment(.center)
            }
            .padding()
        }
    }
}
