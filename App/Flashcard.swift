import SwiftUI

/// Học bằng thẻ có tranh. Chỉ để luyện thêm: không cụm nào lên mốc hay đổi lịch ôn vì flashcard.
struct FlashcardView: View {
    enum Stage { case pick, cards, end }

    /// Màn mở sẵn khi chụp ảnh kiểm tra.
    struct Pose {
        var recalling = false
        var card = ""
        var flipped = false
        /// Đã lật rồi quay lại mặt hình.
        var seen = false
        var end = false
    }

    struct Item: Decodable {
        let card: Card
        let round: Round
    }

    private struct Deck: Decodable, Identifiable { let id: String; let count, drawn, quiz: Int }
    private struct Decks: Decodable { let decks: [Deck]; let most: Int }
    private struct Hand: Decodable { let cards: [Item] }

    @EnvironmentObject private var model: Model
    @Environment(\.dismiss) private var dismiss
    var pose: Pose?
    @State private var stage = Stage.pick
    /// 0 là đố hình, 1 là tự nhớ.
    @State private var mode = 0
    @State private var decks: [Deck] = []
    @State private var most = 20
    @State private var deck = "today"
    @State private var items: [Item] = []
    @State private var at = 0
    @State private var flipped = false
    /// Đã xem mặt sau của thẻ này, nên nghe cụm ở mặt hình không còn lộ đáp án.
    @State private var seen = false
    @State private var picked: String?
    /// Lần lật tự động sau khi trả lời.
    @State private var turning: Task<Void, Never>?
    @State private var hinted = false
    @State private var missed: [Item] = []
    /// Cụm vừa bấm lưu hoặc bỏ lưu trong lượt này.
    @State private var saved: [String: Bool] = [:]

    private var item: Item? { at < items.count ? items[at] : nil }
    private var chosen: Deck? { decks.first { $0.id == deck } }
    private var count: Int { mode == 0 ? chosen?.quiz ?? 0 : min(chosen?.count ?? 0, most) }
    /// Bộ có ít tranh thì đố hình lấy thêm cụm ở ngoài bộ, nên nói trước cho người học biết.
    private var added: Int { mode == 0 ? count - min(chosen?.drawn ?? 0, count) : 0 }
    private var title: String {
        switch stage {
        case .pick: "Flashcard"
        case .cards: "Thẻ \(at + 1) trên \(items.count)"
        case .end: ""
        }
    }

    var body: some View {
        VStack(spacing: 20) {
            StudyHeader(title: title) { dismiss() } trailing: {
                if stage == .cards, let item { bookmark(item.card) } else { Color.clear }
            }
            switch stage {
            case .pick: choosing
            case .cards:
                StepBar(done: at, total: items.count, name: "thẻ")
                if let item { face(item) }
            case .end: ending
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.cream)
        .night()
        .onAppear(perform: open)
        // Đọc sẵn từ lúc thẻ hiện ra, để lật là nghe ngay.
        .task(id: item?.card.id) {
            if let item { await Voice.prepare(item.card.text) }
        }
        .onDisappear {
            turning?.cancel()
            Voice.stop()
            model.reload()
        }
    }

    // MARK: Chọn bộ thẻ

    @ViewBuilder private var choosing: some View {
        Segments(names: ["Đố hình", "Tự nhớ"], at: $mode)
        ScrollView {
            VStack(spacing: 24) {
                fan
                VStack(spacing: 0) {
                    ForEach(decks) { d in
                        deckRow(d)
                        if d.id != decks.last?.id { Divider().overlay(Color.rule).padding(.horizontal, 16) }
                    }
                }
                .padding(.vertical, 4).panel(dense: true)
            }
        }
        .scrollIndicators(.hidden).shadowRoom().scrollBounceBehavior(.basedOnSize)
        if added > 0 {
            Text("Thêm \(added) cụm có hình ở ngoài bộ này.")
                .font(.system(size: 14)).foregroundStyle(Color.mist).multilineTextAlignment(.center)
        }
        Button(count > 0 ? "Bắt đầu \(count) thẻ" : "Bộ này chưa có thẻ", action: start).buttonStyle(GoldButton()).disabled(count == 0)
    }

    /// Ba tranh xòe ra, lấy từ các cụm hôm nay, thiếu thì dùng tranh có sẵn.
    private var fan: some View {
        let ids = (model.today.new.map(\.id) + ["v02", "l24", "t009"]).filter(Picture.has)
        let three = Array(ids.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.prefix(3))
        return ZStack {
            ForEach(Array(three.enumerated().reversed()), id: \.element) { i, id in
                Picture(id: id, radius: 22)
                    .frame(width: i == 0 ? 208 : 168, height: i == 0 ? 166 : 134)
                    .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white, lineWidth: 3))
                    .rotationEffect(.degrees([0, -11, 11][i])).offset(x: [0, -84, 84][i], y: i == 0 ? -4 : 14)
                    .shadow(color: .black.opacity(0.3), radius: 10, y: 6)
            }
        }
        .frame(maxWidth: .infinity).frame(height: three.isEmpty ? 0 : 200)
        .accessibilityHidden(true)
    }

    private func names(_ id: String) -> (name: String, note: String, icon: String) {
        switch id {
        case "today": ("Cụm hôm nay", "Cụm mới của hôm nay", "sunrise")
        case "due": ("Đến hạn ôn", "Xem lại trước khi kiểm tra", "repeat")
        case "weak": ("Hay quên", "Cụm bạn bấm Chưa nhớ", "exclamationmark.triangle")
        default: ("Bộ của tôi", "Cụm bạn tự lưu", "bookmark")
        }
    }

    private func deckRow(_ d: Deck) -> some View {
        let n = names(d.id)
        let on = d.id == deck
        return Button { deck = d.id } label: {
            HStack(spacing: 12) {
                Image(systemName: n.icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.gold)
                    .frame(width: 40, height: 40).background(Color.chip, in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(n.name).font(.system(size: 16, weight: .semibold))
                    Text(n.note).font(.system(size: 14)).foregroundStyle(Color.mist)
                }
                Spacer(minLength: 0)
                Text("\(d.count)").font(.system(size: 17, weight: .bold)).foregroundStyle(Color.gold)
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 24))
                    .foregroundStyle(on ? Color.gold : .dim)
            }
            .padding(.horizontal, 16).padding(.vertical, 12).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(n.name), \(d.count) thẻ. \(n.note)")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: Một thẻ

    @ViewBuilder private func face(_ item: Item) -> some View {
        Group {
            if flipped {
                back(item.card)
            } else if mode == 0 {
                quiz(item)
            } else {
                front(item)
            }
        }
        .id("\(at)-\(flipped)").transition(.flip)
        if let picked, flipped || seen {
            Button("Thẻ tiếp theo") { mark(picked == item.card.id) }.buttonStyle(GoldButton())
        } else if flipped {
            HStack(spacing: 12) {
                Button { mark(false) } label: { Label("Chưa nhớ", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity, minHeight: 60) }
                    .buttonStyle(QuietButton())
                Button { mark(true) } label: { Label("Đã nhớ", systemImage: "checkmark") }.buttonStyle(GoldButton())
            }
        } else if mode == 1 {
            Button("Lật thẻ", action: flip).buttonStyle(GoldButton())
        }
    }

    private func quiz(_ item: Item) -> some View {
        let options = item.round.item?.options ?? []
        return ScrollView {
            VStack(spacing: 16) {
                Button(action: flip) { Picture(id: item.card.id).frame(maxWidth: .infinity).aspectRatio(1.25, contentMode: .fit) }
                    .buttonStyle(.plain).accessibilityLabel("Lật thẻ")
                Text("Cụm nào hợp với hình này?").font(.system(size: 17, weight: .bold)).foregroundStyle(Color.gold)
                Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                    ForEach([0, 2], id: \.self) { i in
                        GridRow {
                            ForEach(options.dropFirst(i).prefix(2)) { o in
                                OptionButton(choice: o, answer: item.card.id, picked: picked, centered: true, pick: choose)
                            }
                        }
                    }
                }
                if seen { ListenButtons(text: item.card.text) }
                turnButton("Chạm vào hình để lật thẻ")
            }
            .padding(16).glass(30, dense: true)
        }
        .scrollIndicators(.hidden).shadowRoom().scrollBounceBehavior(.basedOnSize)
    }

    private func front(_ item: Item) -> some View {
        ScrollView {
            VStack(spacing: 20) {
                if Picture.has(item.card.id) {
                    Picture(id: item.card.id).frame(maxWidth: .infinity).aspectRatio(1.25, contentMode: .fit)
                    Text(item.card.vi).font(.title(28)).foregroundStyle(Color.snow)
                    Text("Nói to cụm tiếng Anh, rồi lật thẻ để so.").font(.system(size: 15)).foregroundStyle(Color.mist)
                } else {
                    cloze(item.round).padding(.vertical, 40)
                }
                if seen {
                    ListenButtons(text: item.card.text)
                } else {
                    HintButton(text: item.card.text, shown: $hinted)
                }
            }
            .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(16).glass(30, dense: true)
        }
        .scrollIndicators(.hidden).shadowRoom().scrollBounceBehavior(.basedOnSize)
    }

    private func turnButton(_ name: String) -> some View {
        Button(action: flip) {
            Label(name, systemImage: "rotate.3d")
                .font(.system(size: 15)).foregroundStyle(Color.mist).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func cloze(_ round: Round) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Điền vào chỗ trống").font(.system(size: 14, weight: .bold)).foregroundStyle(Color.gold)
            Text(gap(round.line)).font(.title(28)).foregroundStyle(Color.snow)
            Text(round.hint).font(.system(size: 16)).foregroundStyle(Color.mist)
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading).padding(8)
    }

    private func back(_ card: Card) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) {
                    if Picture.has(card.id) {
                        Button(action: flip) { Picture(id: card.id).frame(width: 110, height: 88) }
                            .buttonStyle(.plain).accessibilityLabel("Lật lại xem hình")
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(card.text).font(.title(28)).foregroundStyle(Color.snow)
                        if !card.ipa.isEmpty { Text(card.ipa).font(.system(size: 16)).foregroundStyle(Color.mist) }
                    }
                }
                ListenButtons(text: card.text)
                Text(card.en).font(.title(21)).foregroundStyle(Color.gold)
                Text(card.vi).font(.system(size: 16)).foregroundStyle(Color.mist)
                Divider().overlay(Color.rule)
                Text(highlighted(card, color: .gold)).font(.system(size: 17))
                Text(card.exampleVi).font(.system(size: 15)).foregroundStyle(Color.mist)
                Button { Voice.say(card.example) } label: { Label("Nghe câu ví dụ", systemImage: "speaker.wave.2.fill") }
                    .buttonStyle(QuietButton())
                turnButton(Picture.has(card.id) ? "Lật lại xem hình" : "Lật lại mặt trước")
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(20).glass(30, dense: true)
        }
        .scrollIndicators(.hidden).shadowRoom().scrollBounceBehavior(.basedOnSize)
    }

    private func isSaved(_ card: Card) -> Bool { saved[card.id] ?? card.saved ?? false }

    private func bookmark(_ card: Card) -> some View {
        let on = isSaved(card)
        return Button {
            saved[card.id] = !on
            write("keep", ["id": card.id, "on": !on])
        } label: {
            Image(systemName: on ? "bookmark.fill" : "bookmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.gold)
                .frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityLabel(on ? "Bỏ khỏi Bộ của tôi" : "Lưu vào Bộ của tôi")
    }

    // MARK: Xong bộ thẻ

    @ViewBuilder private var ending: some View {
        ScrollView {
            VStack(spacing: 16) {
                Moon(happy: true, size: 104).padding(.top, 48).padding(.bottom, 16)
                Text("Xong \(items.count) thẻ").font(.title(32)).foregroundStyle(Color.snow)
                Text(missed.isEmpty ? "Bạn nhớ hết các thẻ của lượt này." : "Đã nhớ \(items.count - missed.count) thẻ, \(missed.count) thẻ cần xem lại.")
                    .font(.system(size: 16)).foregroundStyle(Color.mist)
                if !missed.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(missed, id: \.card.id) { m in
                            PictureRow(card: m.card) {
                                Text(m.card.en).font(.system(size: 14)).foregroundStyle(Color.gold)
                                Text(m.card.vi).font(.system(size: 14)).foregroundStyle(Color.mist)
                            }
                            if m.card.id != missed.last?.card.id { Divider().overlay(Color.rule).padding(.horizontal, 16) }
                        }
                    }
                    .padding(.vertical, 4).panel(dense: true)
                }
                Text("Flashcard không làm thay đổi lịch ôn.").font(.system(size: 14)).foregroundStyle(Color.mist)
            }
            .multilineTextAlignment(.center)
        }
        .scrollIndicators(.hidden).shadowRoom().scrollBounceBehavior(.basedOnSize)
        if !missed.isEmpty {
            Button("Học lại \(missed.count) thẻ chưa nhớ") { deal(missed.shuffled()) }.buttonStyle(GoldButton())
        }
        Button { dismiss() } label: { Text("Về Hôm nay").frame(maxWidth: .infinity) }.buttonStyle(QuietButton())
    }

    // MARK: Việc của từng nút

    /// Ghi vào lõi mà không vẽ lại widget, vì widget không dùng tới các bộ thẻ.
    private func write(_ op: String, _ args: [String: Any]) {
        Core.run(op, args)
        Cloud.shared.later()
    }

    private func start() {
        var args: [String: Any] = ["deck": deck, "salt": Int.random(in: 0..<1_000_000)]
        if mode == 0 { args["drawn"] = Picture.ids }
        let hand: Hand? = Core.call("flash", args)
        deal(hand?.cards ?? [])
    }

    private func deal(_ list: [Item]) {
        guard !list.isEmpty else { return }
        items = list
        missed = []
        turn(to: 0)
        stage = .cards
    }

    private func turn(to n: Int) {
        Voice.stop()
        turning?.cancel()
        at = n
        flipped = false
        seen = false
        picked = nil
        hinted = false
    }

    /// Lật qua lại giữa hai mặt. Lật tới mặt có chữ thì đọc cụm luôn.
    private func flip() {
        turning?.cancel()
        withAnimation {
            flipped.toggle()
            seen = true
        }
        if flipped, let item { Voice.say(item.card.text) }
    }

    /// Trả lời xong thì chờ một nhịp cho người học thấy đúng sai, rồi thẻ tự lật.
    private func choose(_ id: String) {
        guard picked == nil else { return }
        withAnimation(.snappy) { picked = id }
        turning = Task {
            try? await Task.sleep(for: .seconds(1))
            // Đã tự tay lật hoặc sang thẻ khác thì thôi.
            if !Task.isCancelled, stage == .cards, !flipped { flip() }
        }
    }

    private func mark(_ known: Bool) {
        guard let item else { return }
        write("remember", ["id": item.card.id, "known": known])
        if !known { missed.append(item) }
        if at + 1 < items.count {
            withAnimation(.snappy) { turn(to: at + 1) }
        } else {
            Voice.stop()
            stage = .end
        }
    }

    private func open() {
        guard decks.isEmpty else { return }
        let all: Decks? = Core.call("decks", ["drawn": Picture.ids])
        decks = all?.decks ?? []
        most = all?.most ?? most
        if count == 0 { deck = decks.first { $0.count > 0 }?.id ?? deck }
        guard let pose else { return }
        mode = pose.recalling ? 1 : 0
        guard !pose.card.isEmpty else { return }
        // Ảnh kiểm tra cần đúng một cụm, nên lưu cụm đó rồi lấy từ bộ của tôi.
        Core.run("keep", ["id": pose.card, "on": true])
        let hand: Hand? = Core.call("flash", ["deck": "saved", "salt": 1])
        deal(hand?.cards.filter { $0.card.id == pose.card } ?? [])
        flipped = pose.flipped
        seen = pose.seen
        if pose.end {
            missed = items
            stage = .end
        }
    }
}

/// Lật quanh trục đứng: mặt cũ quay đi trước, rồi mặt mới quay tới.
private struct Turn: ViewModifier {
    let angle: Double

    func body(content: Content) -> some View {
        content.rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.4).opacity(angle == 0 ? 1 : 0)
    }
}

private extension AnyTransition {
    static var flip: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: Turn(angle: -90), identity: Turn(angle: 0)).animation(.easeOut(duration: 0.2).delay(0.18)),
            removal: .modifier(active: Turn(angle: 90), identity: Turn(angle: 0)).animation(.easeIn(duration: 0.18)))
    }
}
