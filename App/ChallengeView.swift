import SwiftUI

/// Thẻ mở thử thách, nằm đầu mục Luyện nói.
struct ChallengeEntry: View {
    let save: ChallengeSave
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                Image(systemName: "waveform").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.gold)
                    .frame(width: 40, height: 40).background(Color.chip, in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Thử thách phát âm").font(.system(size: 16, weight: .semibold))
                    Text(save.best == 0 ? "Nói đúng liên tiếp được bao nhiêu cụm?" : "Chuỗi \(save.streak), kỷ lục \(save.best)")
                        .font(.system(size: 14)).foregroundStyle(Color.mist)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.dim)
            }
            .padding(.horizontal, 20).padding(.vertical, 16).contentShape(.rect)
        }
        .buttonStyle(.plain).glass()
    }
}

/// Thử thách phát âm: tự nói trước, đạt thì chuỗi tăng 1, mỗi chặng 5 cụm có một lần nói lại.
struct ChallengeView: View {
    @StateObject private var run: ChallengeRun
    @Environment(\.scenePhase) private var phase
    private let still: Bool
    private let close: () -> Void

    /// `still` chỉ dùng khi chụp ảnh kiểm tra: giữ nguyên bước đã đặt sẵn.
    init(run: @autoclosure @escaping () -> ChallengeRun, still: Bool = false, close: @escaping () -> Void) {
        _run = StateObject(wrappedValue: run())
        self.still = still
        self.close = close
    }

    var body: some View {
        VStack(spacing: 12) {
            TopBar(title: title) { run.practicing ? run.backToEnding() : close() }
            switch run.step {
            case .intro: intro
            case .stage: cleared
            case .over: over
            default: speaking
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
        .foregroundStyle(Color.cream)
        .talkSky()
        .animation(.snappy, value: run.step)
        .task { if !still { await Grader.shared.warm() } }
        .onChange(of: phase) { _, now in if now == .background { run.pause() } }
        .onDisappear { run.leave() }
    }

    private var title: String {
        if run.practicing { return "Luyện thêm, không tính điểm" }
        return run.step == .over ? "Kết quả" : "Thử thách phát âm"
    }

    // MARK: Trước khi bắt đầu

    @ViewBuilder private var intro: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    stat("Chuỗi hiện tại", run.save.streak, "waveform")
                    stat("Kỷ lục", run.save.best, "star.fill")
                }
                Text("Bạn nói đúng được bao nhiêu cụm liên tiếp?").font(.title(32)).foregroundStyle(Color.snow)
                    .multilineTextAlignment(.center).padding(.vertical, 16)
                rows([("mic.fill", "Nói trước", "Tự nói khi chưa nghe giọng mẫu."),
                      ("speaker.wave.2.fill", "Nghe mẫu", "Nói xong app mới đọc mẫu để bạn so."),
                      ("checkmark", "Chấm điểm", "Từ 80 điểm là đạt, chuỗi tăng thêm 1.")])
                if !run.problem.isEmpty { Text(run.problem).font(.system(size: 15)).foregroundStyle(Color.bad).frosted() }
            }
        }
        .scrollIndicators(.hidden).shadowRoom().scrollBounceBehavior(.basedOnSize)
        note("Mỗi chặng \(ChallengeRun.size) cụm có 1 lần nói lại")
        Button(run.save.streak > 0 ? "Nói tiếp chuỗi \(run.save.streak)" : "Bắt đầu thử thách") { run.next() }.buttonStyle(GoldButton())
    }

    private func stat(_ name: String, _ n: Int, _ icon: String) -> some View {
        HStack(spacing: 12) {
            badge(icon)
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(.system(size: 14)).foregroundStyle(Color.mist).lineLimit(1).minimumScaleFactor(0.8)
                Text("\(n)").font(.title(32)).foregroundStyle(Color.gold)
            }
            Spacer(minLength: 0)
        }
        .padding(16).frame(maxWidth: .infinity).glass()
        .accessibilityElement(children: .combine)
    }

    private func badge(_ icon: String) -> some View {
        Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.gold)
            .frame(width: 40, height: 40).background(Color.chip, in: .circle).accessibilityHidden(true)
    }

    private func rows(_ list: [(icon: String, name: String, text: String)]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.offset) { i, r in
                if i > 0 { Divider().overlay(Color.line.opacity(0.6)) }
                HStack(spacing: 12) {
                    badge(r.icon)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.name).font(.system(size: 16, weight: .semibold))
                        Text(r.text).font(.system(size: 14)).foregroundStyle(Color.mist).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 64).accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 4).glass(dense: true)
    }

    private func note(_ text: String) -> some View { Text(text).font(.system(size: 14, weight: .semibold)).frosted() }

    // MARK: Đang nói

    @ViewBuilder private var speaking: some View {
        if !run.practicing { lamps }
        ScrollView {
            VStack(spacing: 16) {
                phrase
                if !run.problem.isEmpty { unheard }
                if run.step == .passed { praise }
                if run.step == .retry, let p = run.score { retry(p) }
                if run.score != nil {
                    helpers
                } else {
                    Button { withAnimation(.snappy) { run.showsIPA.toggle() } } label: {
                        Label(run.showsIPA ? "Ẩn phiên âm" : "Xem phiên âm", systemImage: run.showsIPA ? "eye.slash.fill" : "eye.fill")
                    }
                    .buttonStyle(QuietButton())
                }
            }
        }
        .scrollIndicators(.hidden).shadowRoom().scrollBounceBehavior(.basedOnSize)
        if run.step == .passed {
            Button(run.practicing ? "Về kết quả" : "Cụm tiếp theo") { run.practicing ? run.backToEnding() : run.forward() }.buttonStyle(GoldButton())
        } else {
            microphone
        }
    }

    private var lamps: some View {
        HStack(spacing: 10) {
            ForEach(0..<ChallengeRun.size, id: \.self) { i in
                let now = i == run.lit && run.step != .passed
                Circle().fill(i < run.lit ? Color.glow : .lamp)
                    .overlay(Circle().strokeBorder(i < run.lit || now ? Color.rim : .edge, lineWidth: now ? 2.5 : 1.5))
                    .frame(width: 20, height: 20)
                    .shadow(color: i < run.lit ? .glow.opacity(0.7) : .clear, radius: 7)
            }
            Text(run.lit == ChallengeRun.size ? "Xong chặng \(run.stage)" : "Chặng \(run.stage)")
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mist).padding(.leading, 6)
            Spacer(minLength: 0)
            Text("Chuỗi \(run.save.streak)").font(.system(size: 16, weight: .bold)).foregroundStyle(Color.gold)
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chặng \(run.stage), đạt \(run.lit) trên \(ChallengeRun.size) cụm. Chuỗi \(run.save.streak)")
    }

    private var phrase: some View {
        VStack(spacing: 10) {
            Text(heading).font(.system(size: 13, weight: .bold)).tracking(0.8).foregroundStyle(run.score?.ok == true ? Color.good : .label)
            PhraseMarks(text: run.item?.text ?? "", words: run.score?.words ?? [])
            if run.showsIPA, let ipa = run.item?.ipa { Text("/\(ipa)/").font(.system(size: 16)).foregroundStyle(Color.gold) }
            Text(run.item?.vi ?? "").font(.system(size: 16)).foregroundStyle(Color.mist)
            switch run.step {
            case .listening: Waves()
            case .grading: ProgressView("Đang chấm…")
            case .ready where !run.save.spare && !run.practicing:
                Text("Chặng này đã hết lần nói lại").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.gold)
            default: EmptyView()
            }
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        .padding(20).frame(maxWidth: .infinity)
        .glass(in: RoundedRectangle(cornerRadius: 32, style: .continuous), edge: run.step == .listening ? .rim : nil)
    }

    private var heading: String {
        guard let p = run.score else { return (run.item?.sentence ?? 0) > 0 ? "NÓI CẢ CÂU NÀY" : "NÓI CỤM NÀY" }
        return p.ok ? "\(p.score) ĐIỂM, ĐẠT" : "\(p.score) ĐIỂM, CẦN 80"
    }

    private var unheard: some View {
        HStack(spacing: 12) {
            badge("mic.slash.fill")
            VStack(alignment: .leading, spacing: 2) {
                Text("Lần này không tính").font(.system(size: 16, weight: .semibold))
                Text(run.problem).font(.system(size: 14)).foregroundStyle(Color.mist).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(20).glass()
        .accessibilityElement(children: .combine)
    }

    private var praise: some View {
        HStack(spacing: 12) {
            Moon(happy: true, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(run.practicing ? "Đạt rồi" : "Chuẩn rồi, chuỗi lên \(run.save.streak)").font(.system(size: 16, weight: .bold)).foregroundStyle(Color.good)
                Text(run.practicing ? "Lần sau gặp lại câu này bạn sẽ nói được." : chase).font(.system(size: 14)).foregroundStyle(Color.mist)
            }
            Spacer(minLength: 0)
        }
        .padding(20).glass()
        .accessibilityElement(children: .combine)
    }

    /// Còn cách kỷ lục cũ bao xa.
    private var chase: String {
        let (now, old) = (run.save.streak, run.save.before)
        if old == 0 { return "Cứ thế nói tiếp nhé." }
        if now > old { return "Kỷ lục mới, lần trước là \(old)." }
        return now == old ? "Bằng kỷ lục rồi, thêm 1 cụm nữa là phá." : "Còn \(old - now) cụm nữa là bằng kỷ lục \(old)."
    }

    private func retry(_ p: Pronunciation) -> some View {
        let list = p.fixes ?? []
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Moon(happy: false, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(run.practicing ? "Chưa đạt, nói lại nhé" : "Còn 1 lần nói lại").font(.system(size: 17, weight: .bold))
                    Text(list.isEmpty ? "Đọc rõ và chậm hơn chút nữa." : "Sửa \(list.count) chỗ này rồi thử nhé.").font(.system(size: 14)).foregroundStyle(Color.mist)
                }
            }
            FixRows(list: list, hear: run.hear(word:))
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading).glass(dense: true)
    }

    private var helpers: some View {
        HStack(spacing: 12) {
            Button { run.hear() } label: { Label("Nghe mẫu", systemImage: "speaker.wave.2.fill").frame(maxWidth: .infinity) }
            if run.recorded {
                Button { run.hearMyself() } label: { Label("Giọng của tôi", systemImage: "person.wave.2.fill").frame(maxWidth: .infinity) }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .buttonStyle(QuietButton())
    }

    private var microphone: some View {
        let busy = run.step == .grading, on = run.step == .listening
        let prompt = on ? "Đang nghe bạn nói" : busy ? "Đang chấm" : run.step == .retry ? "Bấm để nói lại" : "Bấm để nói"
        return VStack(spacing: 14) {
            Button { on ? run.stop() : run.listen() } label: {
                Image(systemName: on ? "stop.fill" : busy ? "waveform" : "mic.fill").font(.system(size: 28, weight: .semibold)).foregroundStyle(busy ? Color.gold : .ink)
                    .frame(width: 76, height: 76).background(busy ? Color.chip : .glow, in: .circle)
                    .overlay(Circle().strokeBorder(busy ? Color.edge : .clear, lineWidth: 2))
                    .shadow(color: .glow.opacity(on ? 0.9 : 0.25), radius: on ? 26 : 10)
            }
            .buttonStyle(.plain).allowsHitTesting(!busy).accessibilityLabel(on ? "Dừng" : prompt)
            Text(prompt).font(.system(size: 16, weight: .semibold)).frosted().accessibilityHidden(true)
        }
        .padding(.top, 4)
    }

    // MARK: Qua chặng

    /// Hai chặng đầu nói cụm, từ chặng 3 nói cả câu.
    @ViewBuilder private var cleared: some View {
        lamps
        ScrollView {
            VStack(spacing: 14) {
                Moon(happy: true, size: 96).padding(.top, 12)
                Text("Qua chặng \(run.stage)").font(.title(32)).foregroundStyle(Color.snow)
                Text(["Chặng sau là những cụm khó hơn.", "Từ đây bạn nói cả câu, không chỉ cụm."][safe: run.stage - 1] ?? "Câu ở chặng sau khó hơn một chút.")
                    .font(.system(size: 16)).foregroundStyle(Color.mist).multilineTextAlignment(.center)
                rows([("checkmark", "Chặng 1", "Cụm vừa trình độ của bạn"),
                      (run.stage >= 2 ? "checkmark" : "mic.fill", "Chặng 2", "Cụm khó hơn một bậc"),
                      ("text.quote", "Chặng 3 trở đi", "Nói cả câu ví dụ có cụm đó")])
            }
        }
        .scrollIndicators(.hidden).shadowRoom().scrollBounceBehavior(.basedOnSize)
        note("Bạn lại có 1 lần nói lại")
        Button("Vào chặng \(run.stage + 1)") { run.next() }.buttonStyle(GoldButton())
    }

    // MARK: Hết lượt

    private func comparison(record: Bool, before: Int) -> String {
        guard before > 0 else { return record ? "Đây là kỷ lục đầu tiên của bạn." : "Cụm đầu khó thật, bạn thử lại nhé." }
        return record ? "Lần trước tốt nhất là \(before)." : "Kỷ lục của bạn vẫn là \(before)."
    }

    @ViewBuilder private var over: some View {
        let streak = run.ending?.streak ?? 0, before = run.ending?.before ?? 0
        let record = streak > before
        let sentence = (run.item?.sentence ?? 0) > 0
        ScrollView {
            VStack(spacing: 14) {
                Moon(happy: streak > 0, size: 96).padding(.top, 12)
                Text(record ? "Kỷ lục mới: \(streak)" : "Chuỗi dừng ở \(streak)").font(.title(32)).foregroundStyle(Color.snow)
                Text(comparison(record: record, before: before))
                    .font(.system(size: 16)).foregroundStyle(Color.mist)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Chuỗi dừng ở \(sentence ? "câu" : "cụm") này, \(run.score?.score ?? 0) điểm").font(.system(size: 16, weight: .semibold))
                    PhraseMarks(text: run.item?.text ?? "", words: run.score?.words ?? []).frame(maxWidth: .infinity)
                    FixRows(list: run.score?.fixes ?? [], hear: run.hear(word:))
                }
                .padding(20).frame(maxWidth: .infinity, alignment: .leading).glass(dense: true)
            }
        }
        .scrollIndicators(.hidden).shadowRoom().scrollBounceBehavior(.basedOnSize)
        Button("Thử lại từ đầu") { run.next() }.buttonStyle(GoldButton())
        HStack(spacing: 12) {
            Button { run.practice() } label: { Label(sentence ? "Luyện câu này" : "Luyện cụm này", systemImage: "mic.fill").frame(maxWidth: .infinity) }
            Button(action: close) { Label("Xong", systemImage: "checkmark").frame(maxWidth: .infinity) }
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .buttonStyle(QuietButton())
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
