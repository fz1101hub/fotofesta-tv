import FotoFestaCore
import SwiftUI

// MARK: - Giochi con regole loro: preferiresti, chi ci va più vicino, quanto mi conosci, dizionario pazzo,
// parole vietate, lupi e villaggio, ripeti la sequenza

struct TableContent: View {
    @Environment(AppModel.self) private var model
    let game: PartyPlay.State

    var body: some View {
        switch game.table {
        case let .choice(state):
            switch game.kind {
            case .know: KnowContent(state: state, waiting: game.waiting, revealed: game.revealed)
            case .dictionary: DictionaryContent(state: state, waiting: game.waiting, voting: game.voting, revealed: game.revealed)
            default: RatherContent(state: state, waiting: game.waiting, revealed: game.revealed)
            }
        case let .number(state): ClosestContent(state: state, waiting: game.waiting, photo: state.asker == nil ? nil : model.playPhoto, revealed: game.revealed)
        case let .taboo(state): TabooContent(state: state, describer: game.special?.name ?? "?", revealed: game.revealed)
        case let .wolves(state): WolvesContent(state: state)
        case let .sequence(state): SequenceContent(state: state)
        case .merchant, .stage, .timeline, .clue, .comic, nil: EmptyView()
        }
    }
}

private func names(_ list: [String]) -> String { list.joined(separator: " · ") }

/// Le due scelte una accanto all'altra; alla fine quanti stanno da una parte e dall'altra.
private struct RatherContent: View {
    let state: ChoiceState
    let waiting: Int?
    let revealed: Bool

    var body: some View {
        let total = state.options.map(\.voters.count).reduce(0, +)
        let most = state.options.map(\.voters.count).max() ?? 0
        VStack(spacing: stage(28)) {
            HStack(spacing: stage(32)) {
                ForEach(state.options) { side in
                    let winner = revealed && total > 0 && side.voters.count == most
                    VStack(spacing: stage(20)) {
                        if revealed {
                            Text(verbatim: "\(total == 0 ? 0 : Int((Double(side.voters.count) * 100 / Double(total)).rounded()))%")
                                .font(.system(size: stage(110), weight: .bold).monospacedDigit())
                        }
                        Text(side.text).font(.system(size: stage(revealed ? 44 : 60), weight: .bold)).lineLimit(revealed ? 4 : 6).minimumScaleFactor(0.6)
                        if revealed, !side.voters.isEmpty {
                            Text(names(side.voters)).font(stageFont(.title3)).opacity(0.8).lineLimit(3).minimumScaleFactor(0.7)
                        }
                    }
                    .modifier(Panel(highlighted: winner))
                }
            }
            if !revealed { Text(answersText(state.answered, waiting)).font(stageFont(.title2).bold()).foregroundStyle(Theme.highlight) }
        }
    }
}

/// Chi si fa indovinare, la domanda con le quattro risposte e, alla fine, quella giusta e chi l'ha presa.
private struct KnowContent: View {
    let state: ChoiceState
    let waiting: Int?
    let revealed: Bool

    var body: some View {
        if let person = state.person {
            VStack(alignment: .leading, spacing: stage(24)) {
                Text(verbatim: "\(person): \(state.question ?? "")").font(stageFont(.title2).bold()).lineLimit(2).minimumScaleFactor(0.7)
                Grid(horizontalSpacing: stage(24), verticalSpacing: stage(24)) {
                    ForEach(Array(stride(from: 0, to: state.options.count, by: 2)), id: \.self) { start in
                        GridRow {
                            ForEach(state.options[start..<min(start + 2, state.options.count)]) { answer($0) }
                        }
                    }
                }
                if revealed {
                    if !state.scores.isEmpty {
                        Text(verbatim: "\(L("know.best", person)): \(names(state.scores.map { "\($0.name) \($0.points)" }))")
                            .font(stageFont(.title3).bold()).foregroundStyle(Theme.highlight).lineLimit(1).minimumScaleFactor(0.6)
                    }
                } else {
                    HStack(spacing: stage(28)) {
                        Text(L(state.personReady ? "know.ready" : "know.thinking", person)).font(stageFont(.title3).bold()).foregroundStyle(Theme.highlight).lineLimit(1).minimumScaleFactor(0.6)
                        Spacer(minLength: 0)
                        Text(answersText(state.answered, waiting)).font(stageFont(.title3)).foregroundStyle(Theme.secondaryText).fixedSize()
                    }
                }
            }
        } else {
            VStack(spacing: stage(28)) {
                Text(verbatim: "🙋").font(.system(size: stage(130)))
                Text(L("know.who")).font(.system(size: stage(52), weight: .bold)).lineLimit(6).minimumScaleFactor(0.6)
            }
            .modifier(Panel())
        }
    }

    private func answer(_ option: Choice) -> some View {
        VStack(alignment: .leading, spacing: stage(8)) {
            Text(option.text).font(stageFont(.title2).bold()).lineLimit(2).minimumScaleFactor(0.6)
            if !option.voters.isEmpty { Text(names(option.voters)).font(stageFont(.callout)).opacity(0.8).lineLimit(2) }
        }
        .foregroundStyle(option.right ? Theme.onHighlight : Color.primary)
        .padding(.horizontal, stage(32))
        .padding(.vertical, stage(16))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(option.right ? Theme.highlight : Theme.panel(0.12), in: RoundedRectangle(cornerRadius: stage(24), style: .continuous))
    }
}

/// La parola strana, poi le definizioni tutte uguali e infine chi le ha inventate.
private struct DictionaryContent: View {
    let state: ChoiceState
    let waiting: Int?
    let voting: Bool
    let revealed: Bool

    var body: some View {
        if state.options.isEmpty {
            VStack(spacing: stage(28)) {
                Text(state.question ?? "").font(.system(size: stage(110), weight: .bold)).foregroundStyle(Theme.highlight).lineLimit(2).minimumScaleFactor(0.5)
                Text(L("dictionary.writing")).font(stageFont(.title2)).lineLimit(4).minimumScaleFactor(0.7)
                Text(answersText(state.answered, waiting)).font(stageFont(.title3)).foregroundStyle(Theme.secondaryText)
            }
            .modifier(Panel())
        } else {
            VStack(alignment: .leading, spacing: stage(20)) {
                HStack(spacing: stage(28)) {
                    Text(state.question ?? "").font(.system(size: stage(60), weight: .bold)).foregroundStyle(Theme.highlight).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 0)
                    if voting { Text(answersText(state.answered, waiting)).font(stageFont(.title3)).foregroundStyle(Theme.secondaryText).fixedSize() }
                }
                ScrollView {
                    VStack(spacing: stage(14)) {
                        // Alla fine quella vera va in cima.
                        ForEach(revealed ? state.options.filter(\.right) + state.options.filter { !$0.right } : state.options) { line in row(line).focusable() }
                    }
                    .padding(.vertical, stage(8))
                }
                .id(revealed)
            }
        }
    }

    private func row(_ line: Choice) -> some View {
        VStack(alignment: .leading, spacing: stage(4)) {
            Text(line.text).font(stageFont(.headline)).lineLimit(2).minimumScaleFactor(0.8)
            if revealed {
                let origin = line.author.map { L("dictionary.by", $0) } ?? L("dictionary.truth")
                Text(verbatim: line.voters.isEmpty ? origin : "\(origin) ← \(names(line.voters))").font(stageFont(.callout)).opacity(0.8).lineLimit(1)
            }
        }
        .foregroundStyle(line.right ? Theme.onHighlight : Color.primary)
        .padding(.horizontal, stage(28))
        .padding(.vertical, stage(14))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(line.right ? Theme.highlight : Theme.panel(0.12), in: RoundedRectangle(cornerRadius: stage(18), style: .continuous))
    }
}

/// Gli anni si leggono senza punti ("1969"), i numeri grandi con ("86.400").
private func readable(_ value: Int64) -> String { value.formatted(.number.grouping(abs(value) < 10_000 ? .never : .automatic)) }

/// La domanda (con la foto, se l'ha scritta un invitato) e poi chi si è avvicinato di più.
private struct ClosestContent: View {
    let state: NumberState
    let waiting: Int?
    let photo: Photo?
    let revealed: Bool

    var body: some View {
        HStack(alignment: .top, spacing: stage(36)) {
            if let photo {
                PhotoImage(photo: photo, fitMode: .contain, maxPixelSize: 1600)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.panel(0.1), in: RoundedRectangle(cornerRadius: stage(24), style: .continuous))
            }
            if revealed, let target = state.target {
                VStack(alignment: .leading, spacing: stage(18)) {
                    Text(state.question ?? "").font(stageFont(.title3)).foregroundStyle(Theme.secondaryText).lineLimit(3).minimumScaleFactor(0.8)
                    BigText(L("closest.answer", readable(target)))
                    if state.ranking.isEmpty { Text(L("play.answers", 0)).font(stageFont(.title3)).foregroundStyle(Theme.secondaryText) }
                    ScrollView {
                        VStack(spacing: stage(14)) {
                            ForEach(Array(state.ranking.enumerated()), id: \.offset) { _, guess in row(guess).focusable() }
                        }
                        .padding(.vertical, stage(8))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                VStack(spacing: stage(32)) {
                    Text(state.question ?? L("closest.writing", state.asker ?? "?"))
                        .font(.system(size: stage(state.asker == nil ? 72 : 48), weight: .bold)).lineLimit(7).minimumScaleFactor(0.5)
                    if state.question != nil { Text(answersText(state.answered, waiting)).font(stageFont(.title2).bold()).foregroundStyle(Theme.highlight) }
                }
                .modifier(Panel())
            }
        }
    }

    private func row(_ guess: NumberState.Guess) -> some View {
        let first = guess.distance == state.ranking.first?.distance
        return HStack(spacing: stage(24)) {
            Text(guess.name).font(stageFont(.title3).bold()).lineLimit(1)
            Spacer(minLength: 0)
            Text(verbatim: guess.distance == 0 ? L("closest.exact") : "± \(readable(guess.distance))").font(stageFont(.callout)).opacity(0.8).fixedSize()
            Text(verbatim: readable(guess.value)).font(stageFont(.title3).bold().monospacedDigit()).fixedSize()
        }
        .foregroundStyle(first ? Theme.onHighlight : Color.primary)
        .padding(.horizontal, stage(28))
        .padding(.vertical, stage(14))
        .background(first ? Theme.highlight : Theme.panel(0.12), in: RoundedRectangle(cornerRadius: stage(18), style: .continuous))
    }
}

/// Il turno di una squadra: la parola non si vede mai prima della fine, chi deve indovinarla guarda la TV.
private struct TabooContent: View {
    let state: TabooState
    let describer: String
    let revealed: Bool

    private func name(_ side: Int) -> String { state.names.indices.contains(side) ? state.names[side] : L("taboo.side", side == 0 ? "A" : "B") }

    var body: some View {
        VStack(alignment: .leading, spacing: stage(28)) {
            HStack(spacing: stage(20)) {
                ForEach(Array(state.scores.enumerated()), id: \.offset) { side, points in
                    let playing = side == state.side && !revealed
                    HStack(spacing: stage(20)) {
                        Text(name(side)).font(stageFont(.title3)).lineLimit(1).minimumScaleFactor(0.6)
                        Text(verbatim: "\(points)").font(stageFont(.title2).bold().monospacedDigit()).foregroundStyle(playing ? Theme.onHighlight : Theme.highlight)
                    }
                    .foregroundStyle(playing ? Theme.onHighlight : Color.primary)
                    .padding(.horizontal, stage(28))
                    .padding(.vertical, stage(12))
                    .background(playing ? Theme.highlight : Theme.panel(0.12), in: RoundedRectangle(cornerRadius: stage(20), style: .continuous))
                }
            }
            if revealed {
                if let last = state.last { BigText(L("taboo.time_up", last)) }
                HStack(alignment: .top, spacing: stage(28)) {
                    words(L("taboo.guessed"), state.guessed)
                    words(L("taboo.burned"), state.burned)
                }
            } else {
                HStack(spacing: stage(36)) {
                    VStack(alignment: .leading, spacing: stage(16)) {
                        Text(name(state.side)).font(stageFont(.title2).bold()).foregroundStyle(Theme.highlight).lineLimit(1)
                        Text(L("taboo.speaks", describer)).font(.system(size: stage(68), weight: .bold)).lineLimit(2).minimumScaleFactor(0.5)
                        Text(L("taboo.rivals")).font(stageFont(.callout)).foregroundStyle(Theme.secondaryText).lineLimit(4)
                        Text(verbatim: "✓ \(state.guessed.count)     ✗ \(state.burned.count)").font(stageFont(.title2).bold())
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    TimelineView(.periodic(from: .now, by: 0.25)) { context in
                        let seconds = secondsLeft(state.deadline, now: context.date)
                        Text(verbatim: "\(seconds)").font(.system(size: stage(200), weight: .bold).monospacedDigit()).foregroundStyle(seconds <= 10 ? Theme.highlight : Color.primary)
                    }
                }
                .modifier(Panel())
            }
        }
    }

    private func words(_ title: String, _ list: [String]) -> some View {
        VStack(alignment: .leading, spacing: stage(12)) {
            Text(verbatim: "\(title): \(list.count)").font(stageFont(.title3).bold()).foregroundStyle(Theme.highlight)
            Text(names(list)).font(stageFont(.title3)).lineLimit(7).minimumScaleFactor(0.7)
        }
        .padding(stage(28))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.panel(0.12), in: RoundedRectangle(cornerRadius: stage(24), style: .continuous))
    }
}

extension WolvesState.Role {
    var title: String {
        switch self {
        case .wolf: L("wolves.role_wolf")
        case .seer: L("wolves.role_seer")
        case .guardian: L("wolves.role_guard")
        case .villager: L("wolves.role_villager")
        }
    }

    fileprivate var emoji: String {
        switch self {
        case .wolf: "🐺"
        case .seer: "🔮"
        case .guardian: "🛡️"
        case .villager: "🏡"
        }
    }
}

extension WolvesState {
    /// Quello che il narratore dice a ogni fase: la TV lo scrive e lo legge ad alta voce.
    var story: String {
        // A partita finita i voti dicono se l'ultimo è uscito di giorno o di notte.
        let byVote = phase == .verdict || seats.contains { $0.votes > 0 }
        let news: String
        if let victim {
            news = L(byVote ? "wolves.out" : "wolves.dawn_victim", victim.name, victim.role?.title ?? "")
        } else {
            news = L(byVote ? "wolves.tie" : saved ? "wolves.dawn_saved" : "wolves.dawn_quiet")
        }
        switch phase {
        case .roles: return L("wolves.roles")
        case .night: return L("wolves.night")
        case .day: return "\(news) \(L("wolves.day"))"
        case .vote: return L("wolves.vote")
        case .verdict: return news
        case .over: return "\(news) \(L(villageWon == true ? "wolves.village_won" : "wolves.wolves_won"))"
        }
    }

    fileprivate var emoji: String {
        switch phase {
        case .roles: "📱"
        case .night: "🌙"
        case .day: "🌅"
        case .vote, .verdict: "🗳️"
        case .over: villageWon == true ? "🏡" : "🐺"
        }
    }
}

/// Il racconto, il tempo e gli abitanti: chi è fuori resta con il suo ruolo, gli altri si scoprono alla fine.
private struct WolvesContent: View {
    let state: WolvesState

    private var sky: Color {
        switch state.phase {
        case .over: Theme.highlight
        case .night: Color(red: 0.08, green: 0.09, blue: 0.23)
        default: Theme.panel(0.1)
        }
    }

    /// La notte è scura anche in una finestra chiara.
    private var ink: Color {
        switch state.phase {
        case .over: Theme.onHighlight
        case .night: .white
        default: .primary
        }
    }

    var body: some View {
        let over = state.phase == .over
        let columns = state.seats.count > 24 ? 6 : state.seats.count > 12 ? 5 : 3
        VStack(alignment: .leading, spacing: stage(28)) {
            HStack(spacing: stage(32)) {
                Text(verbatim: state.emoji).font(.system(size: stage(84)))
                Text(state.story).font(stageFont(.title2).bold()).foregroundStyle(ink).lineLimit(6).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !over {
                    VStack(spacing: stage(6)) {
                        TimelineView(.periodic(from: .now, by: 0.25)) { context in
                            let seconds = secondsLeft(state.deadline, now: context.date)
                            Text(verbatim: "\(seconds / 60):\(String(format: "%02d", seconds % 60))").font(.system(size: stage(72), weight: .bold).monospacedDigit())
                                .foregroundStyle(seconds <= 10 ? Theme.highlight : ink)
                        }
                        if [.roles, .night, .vote].contains(state.phase) {
                            Text(L("wolves.acted", state.acted, state.living)).font(stageFont(.callout)).foregroundStyle(state.phase == .night ? Color(hex: 0xC8CDD6) : Theme.secondaryText)
                        }
                    }
                    .fixedSize()
                }
            }
            .padding(stage(36))
            .frame(maxWidth: .infinity)
            .background(sky, in: RoundedRectangle(cornerRadius: stage(32), style: .continuous))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: stage(18)), count: columns), spacing: stage(18)) {
                ForEach(Array(state.seats.enumerated()), id: \.offset) { _, seat in
                    HStack(spacing: stage(14)) {
                        if let role = seat.role { Text(verbatim: role.emoji) }
                        Text(seat.name).strikethrough(!seat.alive).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        if seat.votes > 0 { Text(verbatim: "\(seat.votes)").bold().foregroundStyle(Theme.highlight) }
                    }
                    .font(state.seats.count > 24 ? stageFont(.callout) : stageFont(.headline))
                    .padding(.horizontal, stage(22))
                    .padding(.vertical, stage(state.seats.count > 24 ? 10 : 14))
                    .background(Theme.panel(0.12), in: RoundedRectangle(cornerRadius: stage(16), style: .continuous))
                    .opacity(seat.alive || over ? 1 : 0.6)
                }
            }
        }
    }
}

/// Colori e forme dei quattro tasti, gli stessi dei telefoni: chi non distingue i colori guarda la forma.
private let pads: [(color: Color, shape: String)] = [
    (Color(red: 0.9, green: 0.22, blue: 0.21), "●"),
    (Color(red: 0.12, green: 0.53, blue: 0.9), "▲"),
    (Color(red: 0.26, green: 0.63, blue: 0.28), "■"),
    (Color(red: 0.99, green: 0.85, blue: 0.21), "★"),
]

/// I quattro tasti che si accendono uno alla volta, ognuno con la sua nota, e chi è ancora in gioco.
private struct SequenceContent: View {
    let state: SequenceState
    @State private var lit: Int?

    var body: some View {
        HStack(spacing: stage(48)) {
            Grid(horizontalSpacing: stage(24), verticalSpacing: stage(24)) {
                GridRow { pad(0); pad(1) }
                GridRow { pad(2); pad(3) }
            }
            .aspectRatio(1, contentMode: .fit)
            VStack(alignment: .leading, spacing: stage(24)) {
                if state.phase == .over {
                    BigText(state.winners.isEmpty ? L("sequence.nobody") : L("sequence.winner", names(state.winners)))
                    if !state.winners.isEmpty { Text(L("sequence.reached", state.level)).font(stageFont(.title2).bold()) }
                } else {
                    Text(L("sequence.level", state.level)).font(stageFont(.title).bold()).foregroundStyle(Theme.highlight)
                    Text(message).font(stageFont(.title2).bold()).lineLimit(3).minimumScaleFactor(0.7)
                    if state.phase == .repeat {
                        TimelineView(.periodic(from: .now, by: 0.25)) { context in
                            let seconds = secondsLeft(state.deadline, now: context.date)
                            Text(verbatim: "\(seconds)").font(.system(size: stage(110), weight: .bold).monospacedDigit()).foregroundStyle(seconds <= 3 ? Theme.highlight : Color.primary)
                        }
                    }
                    people("sequence.in", state.passed.map { "✓\u{a0}\($0)" } + state.waiting)
                }
                people("sequence.out", state.out)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: state.showAt) { await show() }
    }

    private var message: String {
        switch state.phase {
        case .show: L(state.level == 1 && lit == nil ? "sequence.ready" : "sequence.watch")
        case .repeat: L("sequence.repeat")
        default: L("sequence.ready")
        }
    }

    @ViewBuilder private func people(_ title: String, _ list: [String]) -> some View {
        if !list.isEmpty { Text(verbatim: "\(L(title)): \(names(list))").font(stageFont(.title3)).foregroundStyle(Theme.secondaryText).lineLimit(3).minimumScaleFactor(0.8) }
    }

    private func pad(_ index: Int) -> some View {
        RoundedRectangle(cornerRadius: stage(32), style: .continuous)
            .fill(pads[index].color)
            .overlay { Text(verbatim: pads[index].shape).font(.system(size: stage(110), weight: .bold)).foregroundStyle(.white) }
            .opacity(lit == index ? 1 : 0.24)
    }

    private func show() async {
        lit = nil
        for (index, pad) in state.sequence.enumerated() {
            let at = state.showAt.addingTimeInterval(Double(index) * state.step)
            // Chi arriva a metà non sente tutte insieme le note già passate.
            guard Date() <= at.addingTimeInterval(state.step) else { continue }
            try? await Task.sleep(for: .seconds(max(at.timeIntervalSinceNow, 0)))
            if Task.isCancelled { return }
            lit = pad
            PartySynth.playPad(pad)
            try? await Task.sleep(for: .seconds(state.step * 0.7))
            if Task.isCancelled { return }
            lit = nil
        }
    }
}
