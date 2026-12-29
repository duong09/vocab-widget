import AVFoundation

/// Phát giọng đọc mẫu. Giọng chính là Kokoro trong `Narrator`, giọng của iPhone chỉ dùng khi người học chọn hoặc khi có chữ lạ.
/// Có giọng của iOS bỏ qua `rate` của `AVSpeechUtterance`, nên đọc nhanh hay chậm nghe như nhau. Vì vậy app cho iPhone
/// đọc ra file một lần rồi tự phát file đó ở tốc độ cần, giữ nguyên cao độ.
@MainActor
enum Voice {
    /// Tốc độ phát của nút Nghe chậm so với nút Nghe mẫu.
    static let slowRate: Float = 0.6
    private static let synth = AVSpeechSynthesizer()
    private static var player: AVAudioPlayer?
    private static var ready: [String: URL] = [:]
    /// Tăng mỗi lần đọc hoặc dừng, để bản đọc chuẩn bị xong muộn không phát chồng lên.
    private static var turn = 0

    /// Cách đọc của chữ lạ trong từ AI vừa viết, chưa lưu nên lõi chưa biết.
    static var sounds: [Sound] = []

    static func say(_ text: String, slow: Bool = false) {
        stop()
        let mine = turn
        Task {
            let url = await file(text)
            guard mine == turn else { return }
            listenLoud()
            if let url, play(url, slow: slow) { return }
            // Không ghi được ra file thì đọc thẳng.
            synth.speak(utterance(text, slow: slow))
        }
    }

    /// Đọc và đợi tới khi đọc xong. Trả về false khi bị dừng giữa chừng.
    static func finish(_ text: String, ipa: String, voice: VoiceKind, slow: Bool = false) async -> Bool {
        stop()
        let mine = turn
        let url = await file(text, ipa: ipa, voice: voice)
        guard mine == turn, !Task.isCancelled else { return false }
        listenLoud()
        if let url, play(url, slow: slow) {
            while mine == turn, !Task.isCancelled, player?.isPlaying == true { try? await Task.sleep(for: .milliseconds(50)) }
        } else {
            synth.speak(utterance(text, slow: slow))
            repeat { try? await Task.sleep(for: .milliseconds(100)) } while mine == turn && !Task.isCancelled && synth.isSpeaking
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
        synth.stopSpeaking(at: .immediate)
    }

    /// Đọc sẵn ra file để bấm là nghe ngay.
    static func prepare(_ text: String, ipa: String = "", voice: VoiceKind = .chosen) async {
        // Lần đọc đầu sau khi mở app có thể quá 4 giây, nên thử thêm một lần.
        if await file(text, ipa: ipa, voice: voice) == nil { _ = await file(text, ipa: ipa, voice: voice) }
    }

    /// Số đo nhấn nhá của giọng mẫu đọc câu này, để so với người học. Trống khi không đo được.
    /// `saved` là cụm trong kho: giọng mẫu của nó được ghi mà không kèm phiên âm.
    static func melody(_ text: String, ipa: String, saved: Bool = false) async -> String? {
        guard let url = await file(text, ipa: saved ? "" : ipa) else { return nil }
        return await Grader.shared.melody(url, text: text, ipa: ipa)
    }

    private static func play(_ url: URL, slow: Bool) -> Bool {
        guard let p = try? AVAudioPlayer(contentsOf: url) else { return false }
        p.enableRate = true
        p.rate = slow ? slowRate : 1
        player = p
        return p.play()
    }

    private static func file(_ text: String, ipa: String = "", voice: VoiceKind = .chosen) async -> URL? {
        if let url = await Narrator.shared.file(text, voice: voice, sounds: sounds, ipa: ipa) { return url }
        // Mã giọng nằm trong khóa, nên vừa tải giọng mới thì câu cũ được đọc lại bằng giọng đó.
        let key = "\(best?.identifier ?? "")|\(text)"
        if let url = ready[key], FileManager.default.fileExists(atPath: url.path) { return url }
        let url = FileManager.default.temporaryDirectory.appending(path: "doc-\(UUID().uuidString).caf")
        guard await Rendering(url).run(utterance(text, slow: false)) else { return nil }
        ready[key] = url
        return url
    }

    /// Giọng Mỹ tự nhiên nhất đã có trong máy: Premium, rồi Enhanced, rồi giọng sẵn có. iOS không cho app dùng giọng Siri.
    static var best: AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "en-US" && $0.quality.rawValue > AVSpeechSynthesisVoiceQuality.default.rawValue }
            .max { ($0.quality.rawValue, $1.name) < ($1.quality.rawValue, $0.name) }
            ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    static var name: String {
        guard let v = best else { return "Không có" }
        return v.quality == .premium ? "\(v.name), Premium" : v.quality == .enhanced ? "\(v.name), Enhanced" : "\(v.name), bản thường"
    }

    private static func utterance(_ text: String, slow: Bool) -> AVSpeechUtterance {
        let u = AVSpeechUtterance(string: text)
        u.voice = best
        u.rate = AVSpeechUtteranceDefaultSpeechRate * (slow ? 0.5 : 0.9)
        return u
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

/// Một lần đọc ra file.
private final class Rendering: @unchecked Sendable {
    private let synth = AVSpeechSynthesizer()
    private let url: URL
    private let lock = NSLock()
    private var file: AVAudioFile?
    private var waiting: CheckedContinuation<Bool, Never>?

    init(_ url: URL) { self.url = url }

    func run(_ u: AVSpeechUtterance) async -> Bool {
        await withCheckedContinuation { c in
            lock.withLock { waiting = c }
            // Có máy không bao giờ báo xong, nên không đợi quá 4 giây.
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.finish(false) }
            synth.write(u) { self.take($0) }
        }
    }

    private func take(_ buffer: AVAudioBuffer) {
        guard let b = buffer as? AVAudioPCMBuffer else { return finish(false) }
        guard b.frameLength > 1 else { return finish(true) }
        let wrote = lock.withLock { () -> Bool in
            guard waiting != nil else { return true }
            do {
                if file == nil {
                    file = try AVAudioFile(forWriting: url, settings: b.format.settings, commonFormat: b.format.commonFormat, interleaved: b.format.isInterleaved)
                }
                try file?.write(from: b)
                return true
            } catch { return false }
        }
        if !wrote { finish(false) }
    }

    private func finish(_ ok: Bool) {
        let (c, wrote) = lock.withLock { () -> (CheckedContinuation<Bool, Never>?, Bool) in
            defer {
                waiting = nil
                file = nil
            }
            return (waiting, file != nil)
        }
        c?.resume(returning: ok && wrote)
    }
}
