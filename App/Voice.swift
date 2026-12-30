import AVFoundation

/// Phát giọng đọc mẫu. Mọi chỗ trong app chỉ dùng giọng Kokoro của `Narrator`, không dùng giọng có sẵn của iPhone.
/// Mỗi câu được đọc ra file một lần, rồi phát file đó ở tốc độ cần, giữ nguyên cao độ.
@MainActor
enum Voice {
    /// Tốc độ phát của nút Nghe chậm so với nút Nghe mẫu.
    static let slowRate: Float = 0.6
    private static var player: AVAudioPlayer?
    /// Tăng mỗi lần đọc hoặc dừng, để bản đọc chuẩn bị xong muộn không phát chồng lên.
    private static var turn = 0

    /// Cách đọc của chữ lạ trong từ AI vừa viết, chưa lưu nên lõi chưa biết.
    static var sounds: [Sound] = []

    static func say(_ text: String, slow: Bool = false) {
        stop()
        let mine = turn
        Task {
            guard let url = await file(text), mine == turn else { return }
            await start(url, slow: slow, turn: mine)
        }
    }

    /// Đọc và đợi tới khi đọc xong. Trả về false khi bị dừng giữa chừng.
    static func finish(_ text: String, ipa: String, voice: VoiceKind, slow: Bool = false) async -> Bool {
        stop()
        let mine = turn
        let url = await file(text, ipa: ipa, voice: voice)
        guard mine == turn, !Task.isCancelled else { return false }
        if let url, await start(url, slow: slow, turn: mine) {
            while mine == turn, !Task.isCancelled, player?.isPlaying == true { try? await Task.sleep(for: .milliseconds(50)) }
        }
        return mine == turn && !Task.isCancelled
    }

    /// Phát bản ghi của người học.
    static func replay(_ url: URL) {
        stop()
        listenLoud()
        _ = play(url, slow: false)
    }

    private static func listenLoud() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    static func stop() {
        turn += 1
        player?.stop()
        player = nil
    }

    /// Đọc sẵn ra file để bấm là nghe ngay.
    static func prepare(_ text: String, ipa: String = "", voice: VoiceKind = .chosen) async {
        _ = await file(text, ipa: ipa, voice: voice)
    }

    /// Số đo nhấn nhá của giọng mẫu đọc câu này, để so với người học. Trống khi không đo được.
    /// `saved` là cụm trong kho: giọng mẫu của nó được ghi mà không kèm phiên âm.
    static func melody(_ text: String, ipa: String, saved: Bool = false) async -> String? {
        guard let url = await file(text, ipa: saved ? "" : ipa) else { return nil }
        return await Grader.shared.melody(url, text: text, ipa: ipa)
    }

    /// Ngay sau khi thu âm, máy có thể chưa trả lại loa. Lúc đó đợi một nhịp rồi phát lại.
    @discardableResult
    private static func start(_ url: URL, slow: Bool, turn mine: Int) async -> Bool {
        for _ in 0..<3 {
            listenLoud()
            if play(url, slow: slow) { return true }
            try? await Task.sleep(for: .milliseconds(200))
            guard mine == turn else { return false }
        }
        return false
    }

    private static func play(_ url: URL, slow: Bool) -> Bool {
        guard let p = try? AVAudioPlayer(contentsOf: url) else { return false }
        p.enableRate = true
        p.rate = slow ? slowRate : 1
        player = p
        return p.play()
    }

    private static func file(_ text: String, ipa: String = "", voice: VoiceKind = .chosen) async -> URL? {
        await Narrator.shared.file(text, voice: voice, sounds: sounds, ipa: ipa)
    }

    #if DEBUG
    /// Đo thời gian phát thật của hai nút, để máy build kiểm tốc độ khác nhau.
    static func measure(_ text: String) async -> String {
        var out = [text]
        await prepare(text)
        for slow in [false, true] {
            guard let url = await file(text), play(url, slow: slow), let p = player else { return "\(text)|không phát được" }
            let start = ContinuousClock.now
            while p.isPlaying, start.duration(to: .now) < .seconds(20) { try? await Task.sleep(for: .milliseconds(20)) }
            out.append("\(slow ? "chậm" : "mẫu") \(start.duration(to: .now)), file \(p.duration) giây")
        }
        return out.joined(separator: "|")
    }
    #endif
}
