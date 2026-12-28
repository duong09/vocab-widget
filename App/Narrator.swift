import AVFoundation
import CryptoKit

/// Giọng đọc mẫu người học chọn trong Cài đặt.
enum VoiceKind: String, CaseIterable, Identifiable {
    case heart = "af_heart", michael = "am_michael", iphone
    var id: String { rawValue }
    var name: String {
        switch self {
        case .heart: "Nữ, giọng Mỹ"
        case .michael: "Nam, giọng Mỹ"
        case .iphone: "Giọng của iPhone"
        }
    }

    /// Giọng của người nói chuyện cùng, luôn khác giọng đọc mẫu.
    static var partner: VoiceKind { chosen == .michael ? .heart : .michael }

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

    private struct Codes: Decodable { let codes: [Int64] }

    private static let folder: URL = {
        let f = URL.cachesDirectory.appending(path: "giong-doc", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }()

    /// `ipa` để trống thì lõi tự tra. Trả về nil khi không đọc được, ví dụ có chữ ngoài từ điển. Lúc đó app dùng giọng của iPhone.
    func file(_ text: String, voice: VoiceKind, sounds: [Sound], ipa: String = "") -> URL? {
        guard voice != .iphone else { return nil }
        let name = SHA256.hash(data: Data("1|\(voice.rawValue)|\(text)\(ipa.isEmpty ? "" : "|" + ipa)".utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        let url = Self.folder.appending(path: name + ".caf")
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let args: [String: Any] = [
            "text": text, "ipa": ipa, "dict": Bundle.main.path(forResource: "cmudict", ofType: "txt") ?? "",
            "sounds": sounds.map { ["word": $0.word, "phones": $0.phones] },
        ]
        guard let c: Codes = Core.call("speak", args), !c.codes.isEmpty, let audio = run(c.codes, voice.rawValue) else { return nil }
        return Self.write(audio, to: url) ? url : nil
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
