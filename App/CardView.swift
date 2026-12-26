import AVFoundation
import SwiftUI

/// Giọng đọc tiếng Anh có sẵn trong iPhone.
@MainActor
enum Voice {
    private static let synth = AVSpeechSynthesizer()

    static func say(_ text: String, slow: Bool = false) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "en-US")
        u.rate = AVSpeechUtteranceDefaultSpeechRate * (slow ? 0.6 : 0.9)
        synth.speak(u)
    }

    static func stop() { synth.stopSpeaking(at: .immediate) }
}

/// Thẻ cụm từ đầy đủ.
struct CardView: View {
    let card: Card
    @State private var lesson = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                CardBody(card: card)
                if card.rank == 0 {
                    Button("Học cụm này") { lesson = true }.buttonStyle(GoldButton())
                } else {
                    Text(status).font(.system(size: 15)).foregroundStyle(Color.mist).multilineTextAlignment(.center)
                }
            }
            .padding(20)
        }
        .foregroundStyle(Color.cream)
        .night()
        .toolbarBackground(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $lesson) { LessonView(card: card) }
    }

    private var status: String {
        let name = rankNames[card.rank]
        if card.daysLeft < 0 { return name }
        return card.daysLeft == 0 ? "\(name). Đến hạn kiểm tra hôm nay." : "\(name). Kiểm tra lại sau \(card.daysLeft) ngày."
    }
}

/// Thẻ mở ra khi chạm vào widget.
struct CardSheet: View {
    let card: Card
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            CardView(card: card).toolbar { Button("Đóng") { dismiss() } }
        }
    }
}

/// Nghe mẫu và nghe chậm, chia đôi chiều ngang.
struct ListenButtons: View {
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            Button { Voice.say(text) } label: { Label("Nghe mẫu", systemImage: "speaker.wave.2.fill").frame(maxWidth: .infinity) }
            Button { Voice.say(text, slow: true) } label: { Label("Nghe chậm", systemImage: "tortoise.fill").frame(maxWidth: .infinity) }
        }
        .buttonStyle(QuietButton())
    }
}

struct CardBody: View {
    let card: Card

    var body: some View {
        VStack(spacing: 10) {
            Text(card.kind).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.mist)
            Text(card.text).font(.title(38)).foregroundStyle(.white).multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
            VStack(spacing: 4) {
                Text(card.en).font(.title(23)).foregroundStyle(Color.gold)
                Text(card.vi).font(.system(size: 16)).foregroundStyle(Color.mist)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Text(card.ipa).font(.system(size: 18)).foregroundStyle(Color.mist).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
            ListenButtons(text: card.text)
            VStack(alignment: .leading, spacing: 16) {
                section("VÍ DỤ") {
                    Text(highlighted(card, color: .gold))
                    Text(card.exampleVi).font(.system(size: 15)).foregroundStyle(Color.mist)
                    Button { Voice.say(card.example) } label: { Label("Nghe câu ví dụ", systemImage: "speaker.wave.2.fill") }
                        .buttonStyle(QuietButton()).padding(.top, 6)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 12)
        }
        .font(.system(size: 17))
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(Color(hex: 0x0C1E3A).opacity(0.92), in: .rect(cornerRadius: 34))
        .overlay(RoundedRectangle(cornerRadius: 34).strokeBorder(Color(hex: 0x3A5E94), lineWidth: 1.5))
    }

    private func section(_ name: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.system(size: 12, weight: .bold)).tracking(1).foregroundStyle(Color(hex: 0xE0B568))
            content()
        }
    }
}
