import AVFoundation
import Foundation
import Security
import Speech

/// Nghe bằng bộ nhận dạng giọng nói của iPhone.
@MainActor
final class Ear: ObservableObject {
    @Published var listening = false
    @Published var heard = ""
    @Published var problem: String?

    private let engine = AVAudioEngine()
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var done: ((String) -> Void)?
    private var turn = 0

    func start(_ done: @escaping (String) -> Void) {
        problem = nil
        heard = ""
        self.done = done
        Task {
            guard await allowed() else {
                problem = "Hãy bật Micrô và Nhận dạng giọng nói cho app trong Cài đặt của iPhone."
                return
            }
            do { try listen() } catch {
                stopAudio()
                problem = "Không mở được micrô. Bạn thử lại nhé."
            }
        }
    }

    private func allowed() async -> Bool {
        let speech = await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    private func listen() throws {
        guard let recognizer, recognizer.isAvailable else {
            problem = "Máy chưa sẵn sàng nhận dạng tiếng Anh. Bạn thử lại sau."
            return
        }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        let r = SFSpeechAudioBufferRecognitionRequest()
        r.shouldReportPartialResults = true
        // Máy có gói tiếng Anh thì xử lý tại chỗ, âm thanh không rời iPhone.
        r.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        request = r

        let input = engine.inputNode
        input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in r.append(buffer) }
        engine.prepare()
        try engine.start()
        listening = true
        turn += 1
        let mine = turn

        task = recognizer.recognitionTask(with: r) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let ended = result?.isFinal ?? false
            Task { @MainActor in
                guard let self, self.turn == mine, self.listening else { return }
                if let text, !text.isEmpty { self.heard = text }
                if ended || error != nil {
                    self.end()
                } else {
                    self.endAfterSilence(mine, self.heard)
                }
            }
        }
        // Không nghe thấy gì trong 8 giây thì dừng.
        endAfterSilence(mine, "", seconds: 8)
    }

    /// Dừng khi chữ nghe được không đổi trong một lúc.
    private func endAfterSilence(_ mine: Int, _ text: String, seconds: Double = 1.6) {
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            if turn == mine, listening, heard == text { end() }
        }
    }

    func finish() { end() }

    func cancel() {
        done = nil
        end()
    }

    private func end() {
        guard listening else { return }
        listening = false
        turn += 1
        stopAudio()
        done?(heard)
        done = nil
    }

    private func stopAudio() {
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
    }
}

/// Thu một lượt đọc thành WAV 16 kHz để gửi chấm. Tự dừng khi bạn ngừng nói.
@MainActor
final class Tape: ObservableObject {
    @Published var recording = false
    @Published var problem: String?

    private var recorder: AVAudioRecorder?
    private var done: ((Data) -> Void)?
    private let file = FileManager.default.temporaryDirectory.appending(path: "doc.wav")

    func start(_ done: @escaping (Data) -> Void) {
        problem = nil
        self.done = done
        Task {
            guard await AVAudioApplication.requestRecordPermission() else {
                problem = "Hãy bật Micrô cho app trong Cài đặt của iPhone."
                return
            }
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

    /// Dừng sau 1,3 giây im lặng kể từ khi đã nghe tiếng, hoặc sau 10 giây.
    private func watch(_ r: AVAudioRecorder) async {
        var floor: Float = -50
        var spoke = false
        var quiet = 0.0
        for i in 0..<100 {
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
            if spoke, quiet >= 1.3 { break }
        }
        if recorder === r { finish() }
    }

    func finish() {
        guard recording, let r = recorder else { return }
        r.stop()
        recorder = nil
        recording = false
        if let wav = wave() { done?(wav) } else { problem = "Không đọc được bản ghi. Bạn thử lại nhé." }
        done = nil
        try? FileManager.default.removeItem(at: file)
    }

    func cancel() {
        done = nil
        recorder?.stop()
        recorder = nil
        recording = false
    }

    /// Viết lại phần đầu WAV cho gọn, vì iOS chèn thêm khối đệm vào file.
    private func wave() -> Data? {
        guard let f = try? AVAudioFile(forReading: file, commonFormat: .pcmFormatInt16, interleaved: true), f.length > 0,
              let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length)),
              (try? f.read(into: b)) != nil, let samples = b.int16ChannelData
        else { return nil }
        let audio = Data(bytes: samples[0], count: Int(b.frameLength) * 2)
        var d = Data("RIFF".utf8)
        func add(_ v: Int, _ size: Int) { for i in 0..<size { d.append(UInt8(v >> (8 * i) & 0xff)) } }
        add(36 + audio.count, 4)
        d.append(Data("WAVEfmt ".utf8))
        add(16, 4)
        add(1, 2)
        add(1, 2)
        add(16_000, 4)
        add(32_000, 4)
        add(2, 2)
        add(16, 2)
        d.append(Data("data".utf8))
        add(audio.count, 4)
        return d + audio
    }
}

/// Khóa nằm trong Keychain của máy, không nằm trong app hay GitHub.
enum Keychain {
    private static func base(_ name: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: name, kSecAttrService as String: "vocab"]
    }

    static func read(_ name: String) -> String? {
        var q = base(name)
        q[kSecReturnData as String] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func write(_ name: String, _ value: String) {
        SecItemDelete(base(name) as CFDictionary)
        guard !value.isEmpty else { return }
        var q = base(name)
        q[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(q as CFDictionary, nil)
    }
}

/// Chấm phát âm bằng Azure Speech, gói miễn phí F0.
enum Azure {
    struct Trouble: Error { let text: String }

    static var ready: Bool { Keychain.read("azure-key") != nil && Keychain.read("azure-region") != nil }

    /// `place` là tên vùng, hoặc địa chỉ endpoint chép từ Azure.
    static func save(key: String, place: String) {
        var region = place.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let host = URL(string: region)?.host() { region = String(host.prefix { $0 != "." }) }
        Keychain.write("azure-key", key.trimmingCharacters(in: .whitespacesAndNewlines))
        Keychain.write("azure-region", region.replacingOccurrences(of: " ", with: ""))
        Keychain.write("gemini", "")
    }

    static func grade(_ wav: Data, text: String) async -> Result<Pronunciation, Trouble> {
        guard let key = Keychain.read("azure-key"), let region = Keychain.read("azure-region"),
              let url = URL(string: "https://\(region).stt.speech.microsoft.com/speech/recognition/conversation/cognitiveservices/v1?language=en-US&format=detailed")
        else { return .failure(Trouble(text: "Khóa hoặc vùng Azure chưa đúng. Hãy kiểm tra trong Cài đặt.")) }
        let options: [String: Any] = [
            "ReferenceText": text, "GradingSystem": "HundredMark", "Granularity": "Phoneme",
            "Dimension": "Comprehensive", "EnableMiscue": true,
        ]
        var r = URLRequest(url: url)
        r.httpMethod = "POST"
        r.timeoutInterval = 20
        r.httpBody = wav
        r.setValue(key, forHTTPHeaderField: "Ocp-Apim-Subscription-Key")
        r.setValue("audio/wav; codecs=audio/pcm; samplerate=16000", forHTTPHeaderField: "Content-Type")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        r.setValue((try? JSONSerialization.data(withJSONObject: options))?.base64EncodedString(), forHTTPHeaderField: "Pronunciation-Assessment")
        guard let (data, response) = try? await URLSession.shared.data(for: r) else {
            return .failure(Trouble(text: "Không gửi được bản ghi. Hãy kiểm tra mạng và tên vùng Azure."))
        }
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200:
            let p: Pronunciation? = Core.call("pron", ["reply": String(decoding: data, as: UTF8.self), "text": text])
            return p.map { .success($0) } ?? .failure(Trouble(text: "Kết quả chấm không đọc được. Bạn thử lại nhé."))
        case 401, 403: return .failure(Trouble(text: "Azure không nhận khóa này. Hãy kiểm tra khóa và vùng trong Cài đặt."))
        case 429: return .failure(Trouble(text: "Azure đang bận hoặc đã hết lượt miễn phí tháng này. Bạn thử lại sau."))
        case let code: return .failure(Trouble(text: "Azure báo lỗi \(code). Bạn thử lại sau."))
        }
    }
}
