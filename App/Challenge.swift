import Combine
import SwiftUI

/// Lượt thử thách phát âm đang dở. Luật chơi nằm ở lõi, app chỉ giữ lại giữa các lần mở. Chỉ nằm trên iPhone này.
struct ChallengeSave: Codable, Equatable {
    var streak = 0
    var best = 0
    var before = 0
    var spare = true
    var id = ""
    var sentence = 0
    var seen: [String] = []

    fileprivate var dictionary: [String: Any] {
        let d = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(self))
        return d as? [String: Any] ?? [:]
    }

    private static var file: URL { SharedFolder.place.url.appending(path: "thu-thach.json") }

    static func load() -> ChallengeSave {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(ChallengeSave.self, from: $0) } ?? ChallengeSave()
    }

    fileprivate func store() {
        try? JSONEncoder().encode(self).write(to: Self.file, options: .atomic)
    }

    /// Người khác dùng máy thì không thấy chuỗi của người trước.
    static func clear() { try? FileManager.default.removeItem(at: file) }
}

/// Cụm hoặc câu phải nói.
struct ChallengeItem: Decodable, Equatable {
    let id, text, vi, ipa: String
    /// Số thứ tự câu ví dụ, tính từ 1. Số 0 là nói cụm.
    let sentence: Int
}

/// Điều khiển một lượt thử thách: người học tự nói trước, máy chấm, rồi mới đọc mẫu.
@MainActor
final class ChallengeRun: ObservableObject {
    enum Step { case intro, ready, listening, grading, passed, retry, stage, over }

    /// Kết quả của chuỗi vừa dừng.
    struct Ending { let streak, before: Int }

    /// Số cụm trong một chặng, khớp với lõi.
    static let size = 5

    private struct Opened: Decodable { let item: ChallengeItem?; let run: ChallengeSave }
    private struct Scored: Decodable {
        enum End: String, Decodable { case passed, stage, retry, over }
        let end: End
        let streak: Int
        let before: Int?
        let run: ChallengeSave
    }

    @Published private(set) var save = ChallengeSave.load()
    @Published private(set) var step = Step.intro
    @Published private(set) var item: ChallengeItem?
    @Published private(set) var score: Pronunciation?
    @Published private(set) var problem = ""
    @Published private(set) var recorded = false
    @Published private(set) var ending: Ending?
    /// Luyện lại câu làm dừng chuỗi, không tính điểm.
    @Published private(set) var practicing = false
    @Published var showsIPA = false

    /// Điểm của lần làm dừng chuỗi, giữ lại để hiện sau khi luyện thêm.
    private var lastMiss: Pronunciation?
    private var clearedStage = false
    private let tape = Tape()
    private var flow: Task<Void, Never>?
    private var watching: AnyCancellable?
    private let recording = FileManager.default.temporaryDirectory.appending(path: "thu-thach.wav")

    init() {
        watching = tape.$problem.compactMap { $0 }.sink { [weak self] in self?.unheard($0) }
    }

    /// Chuỗi vừa qua chặng vẫn tính vào chặng cũ cho tới khi bấm sang chặng mới.
    private var finishing: Bool { step == .stage || step == .passed && clearedStage }
    var stage: Int { finishing ? save.streak / Self.size : save.streak / Self.size + 1 }
    var lit: Int { finishing ? Self.size : save.streak % Self.size }

    /// Sang cụm kế tiếp, hoặc nói tiếp cụm đang dở.
    func next() {
        halt()
        reset()
        practicing = false
        ending = nil
        clearedStage = false
        let opened: Opened? = Core.call("challenge", ["run": save.dictionary, "salt": Int.random(in: 0..<1_000_000)])
        guard let opened, let item = opened.item else {
            problem = "Không lấy được cụm nào để thử thách. Bạn thoát ra rồi mở lại nhé."
            step = .intro
            return
        }
        keep(opened.run)
        self.item = item
        step = .ready
        // Đọc sẵn mẫu ra file để chấm xong là nghe được ngay.
        Task { await Voice.prepare(item.text) }
    }

    /// Nút chính sau khi đạt.
    func forward() {
        guard clearedStage, step == .passed else { return next() }
        halt()
        step = .stage
    }

    func listen() {
        halt()
        problem = ""
        score = nil
        step = .listening
        if let item { Task { _ = await Voice.melody(item.text, ipa: item.ipa, saved: true) } }
        tape.start(long: (item?.sentence ?? 0) > 0) { [weak self] audio in self?.grade(audio) }
    }

    /// Người học bấm dừng vì đã nói xong.
    func stop() { tape.finish() }

    private func grade(_ audio: [Float]) {
        guard let item else { return }
        step = .grading
        flow = Task {
            let sample = await Voice.melody(item.text, ipa: item.ipa, saved: true)
            let p = await Grader.shared.grade(audio, text: item.text, ipa: item.ipa, sample: sample)
            guard !Task.isCancelled else { return }
            guard let p, p.problem.isEmpty else {
                unheard(p?.problem ?? "Không chấm được bản ghi này. Bạn thử lại nhé.")
                return
            }
            recorded = TalkRun.save(audio, to: recording)
            score = p
            if practicing {
                step = p.ok ? .passed : .retry
            } else {
                settle(p)
            }
            guard step != .over else { return }
            // Cho người học nhìn điểm trước, rồi mới đọc mẫu.
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            _ = await Voice.finish(item.text, ipa: "", voice: .chosen)
        }
    }

    private func settle(_ p: Pronunciation) {
        let scored: Scored? = Core.call("challenge_score", ["run": save.dictionary, "ok": p.ok])
        guard let scored else { return unheard("Không lưu được kết quả. Bạn nói lại nhé.") }
        keep(scored.run)
        switch scored.end {
        case .passed: step = .passed
        case .stage:
            clearedStage = true
            step = .passed
        case .retry: step = .retry
        case .over:
            lastMiss = p
            ending = Ending(streak: scored.streak, before: scored.before ?? 0)
            step = .over
        }
    }

    /// Không có gì để chấm thì lần này không tính.
    private func unheard(_ why: String) {
        problem = why
        score = nil
        step = .ready
    }

    func practice() {
        halt()
        reset()
        practicing = true
        step = .ready
    }

    func backToEnding() {
        halt()
        reset()
        practicing = false
        score = lastMiss
        step = .over
    }

    func hear() {
        guard let item else { return }
        flow?.cancel()
        Voice.say(item.text)
    }

    func hear(word: String) {
        flow?.cancel()
        Voice.say(word)
    }

    func hearMyself() {
        flow?.cancel()
        Voice.replay(recording)
    }

    /// App xuống nền thì dừng thu. Lần nói dở dang không tính.
    func pause() {
        halt()
        if [.listening, .grading].contains(step) { step = .ready }
    }

    func leave() {
        halt()
        try? FileManager.default.removeItem(at: recording)
    }

    private func reset() {
        try? FileManager.default.removeItem(at: recording)
        recorded = false
        score = nil
        problem = ""
        showsIPA = false
    }

    private func halt() {
        flow?.cancel()
        tape.cancel()
        Voice.stop()
    }

    private func keep(_ run: ChallengeSave) {
        save = run
        run.store()
    }

    #if DEBUG
    /// Dừng ở một bước để chụp ảnh kiểm tra.
    func pose(_ step: Step, _ save: ChallengeSave, item: ChallengeItem, score: Pronunciation? = nil, problem: String = "", ending: Ending? = nil) {
        (self.step, self.save, self.item, self.score, self.problem, self.ending) = (step, save, item, score, problem, ending)
        recorded = score != nil
    }
    #endif
}
