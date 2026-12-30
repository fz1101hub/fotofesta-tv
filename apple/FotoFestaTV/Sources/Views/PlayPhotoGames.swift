import FotoFestaCore
import SwiftUI

// MARK: - Giochi con le foto della raccolta: mercante in fiera, la conferenza, doppiaggio dal vivo, prima o
// dopo, foto e indizio, finisci il fumetto

private let medals = ["🥇", "🥈", "🥉"]
/// Le facce dei quattro giudizi, uguali sulla pagina dei telefoni.
private let marks = ["😴", "🤔", "👏", "🏆"]

/// "Risposte: 5 di 7": quante ne mancano tra i telefoni con la pagina aperta.
func answersText(_ answered: Int, _ waiting: Int?) -> String {
    guard let waiting, waiting > 0 || answered > 0 else { return L("play.answers", answered) }
    return waiting == 0 ? L("play.everyone") : L("play.answers_of", answered, answered + waiting)
}

/// I giochi che partono dalle foto della raccolta.
struct PhotoGameContent: View {
    @Environment(AppModel.self) private var model
    let game: PartyPlay.State

    var body: some View {
        switch game.table {
        case let .merchant(state): MerchantContent(state: state, photos: model.collectionPhotos(state.cards.map(\.photo)))
        case let .stage(state): StageContent(state: state, dub: game.kind == .dub, waiting: game.waiting, media: model.collectionPhotos(state.media))
        case let .timeline(state): OrderContent(state: state, waiting: game.waiting)
        case let .clue(state): ClueContent(state: state, waiting: game.waiting, photos: model.collectionPhotos(state.photos))
        case let .comic(state): ComicContent(state: state, game: game, photos: model.collectionPhotos(state.photos))
        default: EmptyView()
        }
    }
}

/// Secondi che mancano, con il simbolo del cronometro.
private struct Countdown: View {
    let deadline: Date?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let seconds = secondsLeft(deadline, now: context.date)
            HStack(spacing: stage(12)) {
                Image(systemName: "timer")
                Text(verbatim: "\(seconds)").monospacedDigit()
            }
            .font(stageFont(.title2).bold())
            .foregroundStyle(seconds <= 5 ? Theme.highlight : Color.primary)
            .fixedSize()
        }
    }
}

/// Una foto con il suo numero: è quello che si sceglie dal telefono.
private struct NumberedPhoto: View {
    let photo: Photo?
    var number: Int?
    var fitMode = FitMode.crop
    var lit = false
    var large = false
    /// Una riga sopra la foto, in basso: di chi è, chi l'ha votata.
    var note: String?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: stage(large ? 28 : 18), style: .continuous)
        ZStack {
            if let photo { PhotoImage(photo: photo, fitMode: fitMode, maxPixelSize: large ? 1600 : 600, placeholder: large).id(photo.id) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topLeading) {
            if let number {
                Text(verbatim: "\(number)")
                    .font((large ? stageFont(.title2) : stageFont(.headline)).bold().monospacedDigit())
                    .foregroundStyle(lit ? Theme.onHighlight : .white)
                    .padding(.horizontal, stage(large ? 26 : 16))
                    .padding(.vertical, stage(large ? 8 : 3))
                    .background(lit ? AnyShapeStyle(Theme.highlight) : AnyShapeStyle(.black.opacity(0.72)), in: Capsule())
                    .padding(stage(large ? 20 : 10))
            }
        }
        .overlay(alignment: .bottom) {
            if let note {
                Text(note)
                    .font(stageFont(.callout))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, stage(16))
                    .padding(.vertical, stage(6))
                    .background(.black.opacity(0.72))
            }
        }
        .background(Theme.panel(0.1), in: shape)
        .clipShape(shape)
        .overlay { if lit { shape.strokeBorder(Theme.highlight, lineWidth: stage(6)) } }
    }
}

/// Righe di foto tutte della stessa misura, anche quando l'ultima è più corta.
private struct PhotoRows<Cell: View>: View {
    let count: Int
    let columns: Int
    @ViewBuilder let cell: (Int) -> Cell

    var body: some View {
        VStack(spacing: stage(14)) {
            ForEach(Array(stride(from: 0, to: count, by: columns)), id: \.self) { start in
                HStack(spacing: stage(14)) {
                    ForEach(start..<(start + columns), id: \.self) { index in
                        if index < count { cell(index) } else { Color.clear }
                    }
                }
            }
        }
    }
}

// MARK: - Mercante in fiera

private struct MerchantContent: View {
    let state: MerchantState
    let photos: [Photo?]

    private func owner(_ card: MerchantState.Card) -> String {
        card.owners.isEmpty ? L("merchant.bank") : card.owners.joined(separator: " + ")
    }

    var body: some View {
        if state.phase == .over {
            podium
        } else if state.phase == .sale, let lot = state.lot {
            HStack(alignment: .top, spacing: stage(44)) {
                NumberedPhoto(photo: photos[lot], number: lot + 1, fitMode: .contain, large: true)
                VStack(alignment: .leading, spacing: stage(20)) {
                    Text(L("merchant.lot", lot + 1)).font(stageFont(.title3)).foregroundStyle(Theme.secondaryText).lineLimit(1)
                    BigText(news)
                    HStack(spacing: stage(36)) {
                        // Durante l'annuncio il tempo non scorre: niente zero.
                        if !state.sold { Countdown(deadline: state.deadline) }
                        Text(L("merchant.lots", state.lots)).font(stageFont(.headline)).foregroundStyle(Theme.secondaryText).lineLimit(1)
                    }
                    .frame(minHeight: stage(70))
                    cards(columns: state.cards.count > 15 ? 6 : 5, owners: false)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        } else {
            VStack(alignment: .leading, spacing: stage(20)) {
                HStack {
                    BigText(news)
                    Spacer(minLength: stage(24))
                    Text(L("merchant.left", state.cards.filter { !$0.out && $0.prize == nil }.count))
                        .font(stageFont(.headline)).foregroundStyle(Theme.secondaryText).lineLimit(1).fixedSize()
                }
                cards(columns: state.cards.count > 16 ? 8 : state.cards.count > 10 ? 6 : 5, owners: true)
            }
        }
    }

    private var news: String {
        if state.phase == .sale {
            if state.sold { return state.bidder.map { L("merchant.sold", $0, state.bid) } ?? L("merchant.unsold") }
            return state.bidder.map { L("merchant.bid", $0, state.bid) } ?? L("merchant.start")
        }
        guard let out = state.lastOut else { return L("merchant.draw") }
        return L(state.cards[out].prize != nil ? "merchant.finalist" : "merchant.out", out + 1, owner(state.cards[out]))
    }

    /// Tutte le carte; quelle uscite si spengono, e quelle all'asta non hanno ancora un nome.
    private func cards(columns: Int, owners: Bool) -> some View {
        PhotoRows(count: state.cards.count, columns: columns) { index in
            let card = state.cards[index]
            NumberedPhoto(
                photo: photos[index], number: index + 1,
                lit: state.phase == .sale ? state.lot == index : card.prize != nil,
                note: owners ? owner(card) : nil
            )
            .opacity(card.out ? 0.16 : 1)
            .animation(.easeOut(duration: 0.5), value: card.out)
        }
    }

    private var podium: some View {
        VStack(alignment: .leading, spacing: stage(24)) {
            BigText(L("merchant.over"))
            HStack(spacing: stage(32)) {
                ForEach(state.cards.indices.filter { state.cards[$0].prize != nil }.sorted { state.cards[$0].prize ?? 0 < state.cards[$1].prize ?? 0 }, id: \.self) { index in
                    let prize = state.cards[index].prize ?? 1
                    VStack(spacing: stage(16)) {
                        NumberedPhoto(photo: photos[index], number: index + 1, lit: prize == 1, large: true)
                        Text(verbatim: "\(medals[prize - 1]) \(owner(state.cards[index]))")
                            .font(stageFont(.title3).bold()).foregroundStyle(prize == 1 ? Theme.highlight : Color.primary).lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
            }
        }
    }
}

// MARK: - La conferenza e il doppiaggio dal vivo

private struct StageContent: View {
    @Environment(AppModel.self) private var model
    let state: StageState
    let dub: Bool
    let waiting: Int?
    let media: [Photo?]

    /// Senza audio: la voce la mette chi è sul palco.
    private var silent: SlideshowSettings {
        var settings = model.settings
        settings.videoSound = false
        settings.fitMode = .contain
        return settings
    }

    var body: some View {
        switch state.phase {
        case .ready:
            VStack(spacing: stage(28)) {
                Text(state.performers.count > 1 ? L("stage.up_two", state.performers[0], state.performers[1]) : L("stage.up_one", state.performers.first ?? "?"))
                    .font(stageFont(.title2).bold()).foregroundStyle(Theme.highlight).lineLimit(2).minimumScaleFactor(0.7)
                Text(verbatim: "«\(state.title)»").font(.system(size: stage(76), weight: .bold)).lineLimit(4).minimumScaleFactor(0.5)
                Text(L(dub ? "stage.dub_hint" : "stage.talk_hint")).font(stageFont(.title3)).foregroundStyle(Theme.secondaryText).lineLimit(3).minimumScaleFactor(0.7)
            }
            .modifier(Panel())
        case .show:
            VStack(spacing: stage(18)) {
                HStack(spacing: stage(36)) {
                    Text(verbatim: "«\(state.title)»").font(stageFont(.title3).bold()).foregroundStyle(Theme.highlight).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    if state.media.count > 1 { Text(verbatim: "\(state.index + 1)/\(state.media.count)").font(stageFont(.title3).monospacedDigit()).fixedSize() }
                    Countdown(deadline: state.deadline)
                }
                ZStack {
                    if let item = media[state.index] {
                        if item.isVideo {
                            // Se il video è corto ricomincia.
                            VideoSlideView(photo: item, settings: silent, playing: true, loop: true) {}.id(item.id)
                        } else {
                            PhotoImage(photo: item, maxPixelSize: 2400).id(item.id)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.panel(0.1))
                .clipShape(RoundedRectangle(cornerRadius: stage(28), style: .continuous))
            }
        case .vote:
            VStack(spacing: stage(32)) {
                Text(verbatim: "👏").font(.system(size: stage(150)))
                Text(L("stage.vote")).font(.system(size: stage(60), weight: .bold)).lineLimit(3).minimumScaleFactor(0.6)
                Text(answersText(state.answered, waiting)).font(stageFont(.title2).bold()).foregroundStyle(Theme.highlight)
            }
            .modifier(Panel())
        case .over:
            let labels = L("stage.marks").components(separatedBy: "|")
            VStack(alignment: .leading, spacing: stage(20)) {
                Text(state.performers.joined(separator: " + ")).font(stageFont(.title2).bold()).lineLimit(1).minimumScaleFactor(0.7)
                if let average = state.average {
                    let verdict = min(max(Int(average.rounded()), 0), marks.count - 1)
                    BigText("\(marks[verdict]) \(labels.indices.contains(verdict) ? labels[verdict] : "")")
                    Text(L("stage.verdict")).font(stageFont(.headline)).foregroundStyle(Theme.secondaryText)
                    let total = max(state.marks.reduce(0, +), 1)
                    ForEach(Array(state.marks.indices.reversed()), id: \.self) { mark in
                        VoteBar(label: "\(marks[mark])  \(labels.indices.contains(mark) ? labels[mark] : "")", votes: state.marks[mark], fraction: CGFloat(state.marks[mark]) / CGFloat(total))
                    }
                } else {
                    Waiting(text: L("stage.no_votes"))
                }
            }
        }
    }
}

// MARK: - Prima o dopo?

private struct OrderContent: View {
    @Environment(AppModel.self) private var model
    let state: TimelineState
    let waiting: Int?

    /// Le foto già in fila; con il risultato la nuova si infila al suo posto.
    private var row: [TimelineState.Placed] {
        guard state.phase == .result, let gap = state.gap, let date = state.photoDate else { return state.line }
        var row = state.line
        row.insert(TimelineState.Placed(photo: state.photo, date: date), at: min(gap, row.count))
        return row
    }

    var body: some View {
        if state.phase == .over {
            VStack(alignment: .leading, spacing: stage(28)) {
                line
                Text(L("timeline.final")).font(stageFont(.headline)).foregroundStyle(Theme.secondaryText)
                BigText(state.scores.isEmpty ? L("timeline.none") : state.scores.enumerated().map { index, score in
                    "\(medals.indices.contains(index) ? medals[index] : "·") \(score.name) \(score.points)"
                }.joined(separator: "   "))
            }
        } else {
            HStack(alignment: .top, spacing: stage(44)) {
                NumberedPhoto(photo: model.collectionPhotos([state.photo])[0], fitMode: .contain, lit: state.photoDate != nil, large: true)
                    .overlay(alignment: .bottom) {
                        Text(state.photoDate.map { moment($0) } ?? "?")
                            .font(stageFont(.title2).bold())
                            .foregroundStyle(state.photoDate != nil ? Theme.onHighlight : .white)
                            .padding(.horizontal, stage(36))
                            .padding(.vertical, stage(10))
                            .background(state.photoDate != nil ? AnyShapeStyle(Theme.highlight) : AnyShapeStyle(.black.opacity(0.72)), in: Capsule())
                            .padding(stage(24))
                    }
                    .frame(width: stage(720))
                VStack(alignment: .leading, spacing: stage(20)) {
                    Text(L("timeline.round", state.round, state.rounds)).font(stageFont(.headline)).foregroundStyle(Theme.secondaryText)
                    BigText(state.gap == nil ? L("timeline.where") : state.right.isEmpty ? L("timeline.none") : L("timeline.right", state.right.joined(separator: " · ")))
                    if state.gap == nil {
                        HStack(spacing: stage(36)) {
                            Countdown(deadline: state.deadline)
                            Text(answersText(state.answered, waiting)).font(stageFont(.title3)).foregroundStyle(Theme.secondaryText).lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                    line
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    private var line: some View {
        let shown = row
        let photos = model.collectionPhotos(shown.map(\.photo))
        return HStack(alignment: .top, spacing: stage(14)) {
            ForEach(Array(shown.enumerated()), id: \.element.photo) { index, placed in
                let fresh = state.phase == .result && placed.photo == state.photo
                VStack(spacing: stage(10)) {
                    NumberedPhoto(photo: photos[index], lit: fresh)
                    Text(moment(placed.date))
                        .font(stageFont(.callout)).foregroundStyle(fresh ? Theme.highlight : Color.primary)
                        .multilineTextAlignment(.center).lineLimit(2, reservesSpace: true).minimumScaleFactor(0.7)
                }
            }
        }
        .animation(.easeOut(duration: 0.4), value: shown.count)
    }

    /// La data quanto basta per distinguere le foto in fila.
    private func moment(_ date: Date) -> String {
        switch state.grain {
        case .month: date.formatted(.dateTime.month(.abbreviated).year())
        case .day: date.formatted(.dateTime.day().month(.abbreviated).year())
        case .time: date.formatted(.dateTime.hour().minute())
        case .moment: date.formatted(.dateTime.day().month(.abbreviated).hour().minute())
        }
    }
}

// MARK: - Foto e indizio

private struct ClueContent: View {
    let state: ClueState
    let waiting: Int?
    let photos: [Photo?]

    private var status: String {
        guard let right = state.right else { return answersText(state.answered, waiting) }
        let found = state.voters[right].count
        return L(found == 0 ? "clue.nobody" : found == state.answered && found > 1 ? "clue.everybody" : "clue.perfect")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: stage(20)) {
            if let clue = state.clue {
                HStack(spacing: stage(36)) {
                    VStack(alignment: .leading, spacing: stage(4)) {
                        Text(L("clue.from", state.narrator)).font(stageFont(.callout)).foregroundStyle(Theme.secondaryText).lineLimit(1)
                        Text(verbatim: "«\(clue)»").font(stageFont(.title2).bold()).foregroundStyle(Theme.highlight).lineLimit(2).minimumScaleFactor(0.6)
                    }
                    Spacer(minLength: 0)
                    Text(status).font(stageFont(.headline)).multilineTextAlignment(.trailing).lineLimit(2).frame(maxWidth: stage(520), alignment: .trailing)
                }
            } else {
                BigText(L("clue.writing", state.narrator))
            }
            PhotoRows(count: state.photos.count, columns: 4) { index in
                let voters = state.voters.indices.contains(index) ? state.voters[index] : []
                NumberedPhoto(photo: photos[index], number: index + 1, lit: state.right == index, note: voters.isEmpty ? nil : voters.joined(separator: " · "))
                    .opacity(state.right == nil || state.right == index ? 1 : 0.4)
            }
        }
    }
}

// MARK: - Finisci il fumetto

private struct ComicContent: View {
    let state: ComicState
    let game: PartyPlay.State
    let photos: [Photo?]

    private var title: String {
        if let best = state.best { return L("play.caption_winner", best.author ?? "?") }
        if game.revealed { return L("play.caption_none") }
        if game.voting { return "\(L("play.caption_vote")) · \(answersText(state.answered, game.waiting))" }
        return state.answered == 0 ? L("play.waiting_lines") : answersText(state.answered, game.waiting)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: stage(24)) {
            Text(title).font(stageFont(.title2).bold()).foregroundStyle(Theme.highlight).lineLimit(1).minimumScaleFactor(0.6)
            HStack(alignment: .top, spacing: stage(24)) {
                ForEach(photos.indices, id: \.self) { index in panel(index) }
                if game.voting || game.revealed && state.options.count > 1 {
                    ScrollView {
                        VStack(spacing: stage(14)) {
                            ForEach(game.revealed ? state.options.sorted { $0.voters.count > $1.voters.count } : state.options) { line($0).focusable() }
                        }
                        .padding(.vertical, stage(8))
                    }
                    // Alla fine l'ordine cambia: la lista riparte dall'alto, dalla vincente.
                    .id(game.revealed)
                    .frame(width: stage(560))
                }
            }
        }
    }

    /// Una vignetta: la battuta in un fumetto bianco e, sotto, la foto.
    private func panel(_ index: Int) -> some View {
        let last = index == photos.count - 1
        let lit = last && state.best != nil
        return VStack(spacing: stage(14)) {
            VStack(spacing: stage(4)) {
                Text(index == 0 ? state.opening : last ? state.best?.text ?? "…" : state.middle)
                    .font(stageFont(.headline)).lineLimit(5).minimumScaleFactor(0.6)
                if lit, let author = state.best?.author { Text(author).font(stageFont(.callout)).lineLimit(1).opacity(0.85) }
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(lit ? Theme.onHighlight : .black)
            .padding(stage(20))
            .frame(maxWidth: .infinity)
            .frame(height: stage(220))
            .background(lit ? AnyShapeStyle(Theme.highlight) : AnyShapeStyle(.white), in: RoundedRectangle(cornerRadius: stage(28), style: .continuous))
            // Bianco su bianco, in una finestra chiara, il fumetto non si vedrebbe.
            .overlay { RoundedRectangle(cornerRadius: stage(28), style: .continuous).strokeBorder(.black.opacity(lit ? 0 : 0.2), lineWidth: stage(3)) }
            NumberedPhoto(photo: photos[index], lit: lit, large: true)
        }
    }

    private func line(_ option: Choice) -> some View {
        VStack(alignment: .leading, spacing: stage(4)) {
            Text(option.text).font(stageFont(.headline)).lineLimit(3).minimumScaleFactor(0.8)
            if let author = option.author {
                HStack(spacing: stage(16)) {
                    Text(author).lineLimit(1).opacity(0.8)
                    Spacer(minLength: 0)
                    Text(LP("poll.votes", option.voters.count)).fixedSize()
                }
                .font(stageFont(.callout))
            }
        }
        .foregroundStyle(option.right ? Theme.onHighlight : Color.primary)
        .padding(.horizontal, stage(24))
        .padding(.vertical, stage(16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(option.right ? Theme.highlight : Theme.panel(0.12), in: RoundedRectangle(cornerRadius: stage(18), style: .continuous))
    }
}
