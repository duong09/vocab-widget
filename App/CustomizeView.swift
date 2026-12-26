import SwiftUI

/// Khung xem trước widget Màn hình chính, rộng hết chiều ngang chỗ đặt nó.
struct HomeFrame: View {
    let entry: Entry
    var compact = false

    var body: some View {
        HomeCard(entry: entry, compact: compact)
            .padding(compact ? 12 : 16)
            .frame(maxWidth: .infinity).frame(height: compact ? 170 : nil)
            .frame(minHeight: compact ? nil : 300, idealHeight: compact ? nil : 382)
            .background { NightSky(stars: 0.35) }
            .clipShape(.rect(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.gold, lineWidth: 1.5))
    }
}

/// Chọn thông tin hiện trên widget. Màn hình chính và Màn hình khóa có lựa chọn riêng.
struct CustomizeView: View {
    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    @State var onLock = false
    @State private var home = Look()
    @State private var lock = Look()
    @State private var minutes = 5
    @State private var entry: Entry?

    private var look: Binding<Look> { onLock ? $lock : $home }

    private var preview: Entry? {
        guard var e = entry else { return nil }
        e.kind = "full"
        e.home = home
        e.lock = lock
        return e
    }

    private var changed: Bool { home != model.today.home || lock != model.today.lock || minutes != model.today.minutes }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                Picker("Nơi đặt", selection: $onLock) {
                    Text("Màn hình chính").tag(false)
                    Text("Màn hình khóa").tag(true)
                }
                .pickerStyle(.segmented)
                if let preview {
                    if onLock {
                        LockCard(entry: preview).frame(width: 172, height: 76).foregroundStyle(.white)
                            .frame(maxWidth: .infinity).frame(height: 116)
                            .background(Color.deep, in: .rect(cornerRadius: 24))
                            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.line, lineWidth: 1))
                    } else {
                        HomeFrame(entry: preview, compact: true).allowsHitTesting(false)
                    }
                }
            }
            .padding(.horizontal, 12).padding(.bottom, 12)
            ScrollView {
                VStack(spacing: 16) {
                    pace
                    content
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Chữ in hoa").font(.system(size: 17, weight: .semibold))
                            Text("Cho cụm từ và nghĩa Việt").font(.system(size: 14)).foregroundStyle(Color.mist)
                        }
                        Spacer()
                        Toggle("Chữ in hoa", isOn: look.upper).labelsHidden().tint(.gold)
                    }
                    .padding(16).panel()
                }
                .padding(.horizontal, 20).padding(.vertical, 8)
            }
            .scrollIndicators(.hidden)
            Button("Lưu và áp dụng") {
                model.change("look", ["home": home.dictionary, "lock": lock.dictionary, "minutes": minutes])
                dismiss()
            }
            .buttonStyle(GoldButton()).disabled(!changed)
            .padding(.horizontal, 20).padding(.vertical, 12)
        }
        .foregroundStyle(Color.cream)
        .night()
        .navigationTitle("Tùy chỉnh hiển thị")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            home = model.today.home
            lock = model.today.lock
            minutes = model.today.minutes
            let t: Timetable? = Core.call("timeline", ["count": 1])
            entry = t?.entries.first
        }
    }

    private var pace: some View {
        HStack {
            Label("Đổi cụm", systemImage: "timer").font(.system(size: 17, weight: .semibold))
            Spacer()
            Picker("Đổi cụm", selection: $minutes) {
                ForEach([5, 10, 15, 30], id: \.self) { Text("Mỗi \($0) phút").tag($0) }
                Text("Mỗi giờ").tag(60)
            }
            .tint(.gold)
        }
        .padding(.leading, 16).padding(.trailing, 8).frame(minHeight: 60).panel()
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Thông tin hiện trên widget").font(.system(size: 17, weight: .semibold))
                Text(onLock ? "Càng ít mục, chữ càng lớn." : "Chữ tự co giãn cho vừa khung.").font(.system(size: 14)).foregroundStyle(Color.mist)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                tile("Cụm tiếng Anh", "textformat", look.phrase, locked: !look.wrappedValue.meaning)
                tile("Nghĩa Việt", "character.bubble", look.meaning, locked: !look.wrappedValue.phrase)
                tile("Định nghĩa", "book", look.definition)
                tile("Câu ví dụ", "quote.opening", look.example)
                tile("Phiên âm", "waveform", look.ipa)
                tile("Loại cụm", "tag", look.kind)
            }
            if look.wrappedValue.kind {
                HStack {
                    Text("Đặt loại cụm").font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Picker("Đặt loại cụm", selection: look.kind_at) {
                        Text("Cạnh cụm").tag("phrase")
                        Text("Trước nghĩa Việt").tag("meaning")
                        Text("Trước định nghĩa").tag("definition")
                    }
                    .tint(.gold)
                }
            }
        }
        .padding(16).panel()
    }

    /// `locked`: mục cuối cùng còn lại trong cụm và nghĩa thì không tắt được.
    private func tile(_ name: String, _ icon: String, _ on: Binding<Bool>, locked: Bool = false) -> some View {
        Button {
            if !(locked && on.wrappedValue) { on.wrappedValue.toggle() }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 16, weight: .semibold)).frame(width: 22)
                    .foregroundStyle(on.wrappedValue ? Color.gold : .mist)
                Text(name).font(.system(size: 14, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.85).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: on.wrappedValue ? "checkmark.circle.fill" : "circle").font(.system(size: 20))
                    .foregroundStyle(on.wrappedValue ? Color.gold : Color(hex: 0x7F90AC))
            }
            .padding(.horizontal, 12).frame(minHeight: 54)
            .background(on.wrappedValue ? Color.gold.opacity(0.14) : Color(hex: 0x14253F), in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(on.wrappedValue ? Color.gold : Color(hex: 0x46638D), lineWidth: 1.5))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on.wrappedValue ? .isSelected : [])
    }
}
