import AVFoundation
import CryptoKit

/// Giọng đọc mẫu người học chọn trong Cài đặt.
enum VoiceKind: String, CaseIterable, Identifiable {
    case heart = "af_heart", michael = "am_michael"
    var id: String { rawValue }
    var name: String {
        switch self {
        case .heart: "Nữ, giọng Mỹ"
        case .michael: "Nam, giọng Mỹ"
        }
    }

    /// Giọng của người nói chuyện cùng, luôn khác giọng đọc mẫu.
    static var partner: VoiceKind { chosen == .michael ? .heart : .michael }

    /// Ai từng chọn giọng của iPhone ở bản cũ thì chuyển sang giọng nữ.
    static var chosen: VoiceKind {
        get { UserDefaults.standard.string(forKey: "giong-doc").flatMap(VoiceKind.init) ?? .heart }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "giong-doc") }
    }
}

/// Giọng đọc Kokoro chạy ngay trên iPhone, không cần mạng. Câu đã đọc được giữ thành file nên lần sau nghe ngay.
actor Narrator {
    static let shared = Narrator()
    private var session: UnsafeMutableRawPointer?
    private var styles: [String: [Float]] = [:]

    /// Câu dài được chia thành nhiều đoạn. `guessed` là có chữ lạ, lõi đoán cách đọc theo mặt chữ.
    private struct Script: Decodable {
        let parts: [[Int64]]
        let guessed: Bool
    }

    private static let folder = URL.cachesDirectory.appending(path: "giong-doc", directoryHint: .isDirectory)

    private static func place(_ key: String) -> URL {
        folder.appending(path: SHA256.hash(data: Data(key.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() + ".caf")
    }

    /// `ipa` để trống thì lõi tự tra. Chỉ trả về nil khi câu không có chữ nào đọc được hoặc máy thiếu bộ nhớ.
    func file(_ text: String, voice: VoiceKind, sounds: [Sound], ipa: String = "") -> URL? {
        let key = "1|\(voice.rawValue)|\(text)\(ipa.isEmpty ? "" : "|" + ipa)"
        var url = Self.place(key)
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let args: [String: Any] = [
            "text": text, "ipa": ipa, "dict": Bundle.main.path(forResource: "cmudict", ofType: "txt") ?? "",
            "sounds": sounds.map { ["word": $0.word, "phones": $0.phones] },
        ]
        guard let script: Script = Core.call("speak", args), !script.parts.isEmpty else { return nil }
        if script.guessed {
            // Từ này có thể có phiên âm đúng sau khi được lưu, nên file đoán mang tên riêng để không bị dùng lại.
            url = Self.place("\(key)|\(script.parts)")
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        guard let audio = read(script.parts, voice.rawValue) else { return nil }
        // iOS có thể dọn thư mục này bất cứ lúc nào.
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        return Self.write(audio, to: url) ? url : nil
    }

    private func read(_ parts: [[Int64]], _ voice: String) -> [Float]? {
        var audio: [Float] = []
        for codes in parts {
            if let piece = run(codes, voice) {
                audio += piece
                continue
            }
            // Mở lại model rồi thử thêm một lần.
            rest()
            guard let piece = run(codes, voice) else { return nil }
            audio += piece
        }
        return audio
    }

    /// Trả lại bộ nhớ khi app xuống nền hoặc máy thiếu bộ nhớ.
    func rest() {
        phones_close(session)
        session = nil
    }

    private func run(_ codes: [Int64], _ voice: String) -> [Float]? {
        if session == nil, let path = Bundle.main.path(forResource: "kokoro", ofType: "onnx") { session = phones_open(path) }
        if styles[voice] == nil, let u = Bundle.main.url(forResource: voice, withExtension: "bin"), let d = try? Data(contentsOf: u) {
            styles[voice] = d.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        }
        // Mỗi độ dài câu có một kiểu giọng riêng, 256 số.
        guard let session, let all = styles[voice], all.count >= (codes.count + 1) * 256 else { return nil }
        let style = Array(all[codes.count * 256..<(codes.count + 1) * 256])
        let ids: [Int64] = [0] + codes + [0]
        var length = 0
        guard let raw = speech_run(session, ids, ids.count, style, 1, &length) else { return nil }
        defer { phones_free(raw) }
        let audio = Array(UnsafeBufferPointer(start: raw, count: length))
        return audio.contains { !$0.isFinite } ? nil : audio
    }

    private static func write(_ audio: [Float], to url: URL) -> Bool {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 24000, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(audio.count)), let data = buffer.floatChannelData
        else { return false }
        buffer.frameLength = buffer.frameCapacity
        data[0].update(from: audio, count: audio.count)
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 24000, AVNumberOfChannelsKey: 1,
                                       AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
        // Ghi vào file tạm rồi mới đổi tên, để không bao giờ phát một file dở.
        let part = url.deletingPathExtension().appendingPathExtension("tam.caf")
        do {
            let f = try AVAudioFile(forWriting: part, settings: settings)
            try f.write(from: buffer)
        } catch { return false }
        try? FileManager.default.removeItem(at: url)
        return (try? FileManager.default.moveItem(at: part, to: url)) != nil
    }
}
