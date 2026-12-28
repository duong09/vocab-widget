import AVFoundation
import Foundation

/// Thu một lượt đọc ở 16 kHz để chấm. Tự dừng khi bạn ngừng nói.
@MainActor
final class Tape: ObservableObject {
    @Published var recording = false
    @Published var problem: String?

    private var recorder: AVAudioRecorder?
    private var done: (([Float]) -> Void)?
    private let file = FileManager.default.temporaryDirectory.appending(path: "doc.wav")

    /// Đọc cả câu thì được đọc lâu hơn và ngắt nghỉ dài hơn.
    private var long = false

    func start(long: Bool = false, _ done: @escaping ([Float]) -> Void) {
        problem = nil
        self.long = long
        self.done = done
        Task {
            guard await AVAudioApplication.requestRecordPermission() else {
                problem = "Hãy bật Micrô cho app trong Cài đặt của iPhone."
                return
            }
            // Người học có thể đã thoát trong lúc hỏi quyền.
            guard self.done != nil else { return }
            do { try record() } catch { problem = "Không mở được micrô. Bạn thử lại nhé." }
        }
    }

    private func record() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
        try session.setActive(true)
        let r = try AVAudioRecorder(url: file, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
        ])
        r.isMeteringEnabled = true
        guard r.record() else { throw CocoaError(.fileWriteUnknown) }
        recorder = r
        recording = true
        Task { await watch(r) }
    }

    /// Dừng sau 1,3 giây im lặng kể từ khi đã nghe tiếng, hoặc sau 10 giây. Đọc cả câu thì 2 giây và 20 giây.
    private func watch(_ r: AVAudioRecorder) async {
        var floor: Float = -50
        var spoke = false
        var quiet = 0.0
        for i in 0..<(long ? 200 : 100) {
            try? await Task.sleep(for: .milliseconds(100))
            guard recording, recorder === r else { return }
            r.updateMeters()
            let level = r.averagePower(forChannel: 0)
            if i < 3 { floor = max(floor, min(level, -35)) }
            if level > floor + 12 {
                spoke = true
                quiet = 0
            } else {
                quiet += 0.1
            }
            if spoke, quiet >= (long ? 2 : 1.3) { break }
        }
        if recorder === r { finish() }
    }

    func finish() {
        guard recording, let r = recorder else { return }
        r.stop()
        recorder = nil
        recording = false
        if let audio = Self.samples(file) { done?(audio) } else { problem = "Không đọc được bản ghi. Bạn thử lại nhé." }
        done = nil
        try? FileManager.default.removeItem(at: file)
    }

    func cancel() {
        done = nil
        recorder?.stop()
        recorder = nil
        recording = false
    }

    nonisolated static func samples(_ file: URL) -> [Float]? {
        guard let f = try? AVAudioFile(forReading: file, commonFormat: .pcmFormatFloat32, interleaved: false), f.length > 0,
              let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length)),
              (try? f.read(into: b)) != nil, let data = b.floatChannelData
        else { return nil }
        return Array(UnsafeBufferPointer(start: data[0], count: Int(b.frameLength)))
    }
}

/// Chấm phát âm bằng model âm nằm sẵn trong app. Không cần mạng, bản ghi không rời iPhone.
actor Grader {
    static let shared = Grader()
    private var session: UnsafeMutableRawPointer?

    /// Mở model mất khoảng một giây nên gọi trước khi người học đọc.
    func warm() {
        guard session == nil, let path = Bundle.main.path(forResource: "phones", ofType: "onnx") else { return }
        session = phones_open(path)
    }

    /// Hai đầu ra của model âm, mỗi khung một hàng.
    private typealias Heard = (logits: UnsafePointer<Float>?, frames: Int, vocab: Int, hidden: UnsafePointer<Float>?, dim: Int)

    /// `sentence` là số thứ tự câu ví dụ, tính từ 1. Số 0 là chấm cụm.
    func grade(_ audio: [Float], id: String, sentence: Int = 0) -> Pronunciation? {
        grade(audio) { vocab_grade(id, Int32(sentence), $0.logits, $0.frames, $0.vocab, $0.hidden, $0.dim) }
    }

    /// Chấm một câu không có trong kho, `ipa` do lõi trả về cùng bài luyện nói.
    func grade(_ audio: [Float], text: String, ipa: String) -> Pronunciation? {
        grade(audio) { vocab_grade_text(text, ipa, $0.logits, $0.frames, $0.vocab, $0.hidden, $0.dim) }
    }

    private func grade(_ audio: [Float], with score: (Heard) -> UnsafeMutablePointer<CChar>?) -> Pronunciation? {
        warm()
        guard let audio = Self.trim(audio) else {
            return Pronunciation(ok: false, score: 0, words: [], problem: "Không nghe rõ tiếng bạn. Hãy đọc to hơn, gần micrô hơn.")
        }
        var logits: UnsafeMutablePointer<Float>?, hidden: UnsafeMutablePointer<Float>?
        var frames = 0, vocab = 0, dim = 0
        guard phones_run(session, audio, audio.count, &logits, &hidden, &frames, &vocab, &dim) == 1 else { return nil }
        defer {
            phones_free(logits)
            phones_free(hidden)
        }
        guard let raw = score((UnsafePointer(logits), frames, vocab, UnsafePointer(hidden), dim)) else { return nil }
        defer { vocab_free(raw) }
        return try? JSONDecoder().decode(Pronunciation.self, from: Data(String(cString: raw).utf8))
    }

    /// Bỏ phần im lặng ở hai đầu, chừa lại 0,3 giây. Trả về nil khi gần như không có tiếng.
    private static func trim(_ audio: [Float]) -> [Float]? {
        let step = 320
        let power = stride(from: 0, to: audio.count - step, by: step).map { i in
            audio[i..<i + step].reduce(0) { $0 + $1 * $1 } / Float(step)
        }
        guard let top = power.max(), top > 1e-6, let first = power.firstIndex(where: { $0 > top / 1000 }),
              let last = power.lastIndex(where: { $0 > top / 1000 })
        else { return nil }
        return Array(audio[max(0, (first - 15) * step)..<min(audio.count, (last + 16) * step)])
    }
}
