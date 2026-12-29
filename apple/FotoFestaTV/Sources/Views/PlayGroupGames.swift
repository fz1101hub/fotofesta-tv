import FotoFestaCore
import SwiftUI

// MARK: - Giochi di gruppo: chi è più probabile, nomi cose città, mimo, obbligo o verità

/// Secondi che mancano a `deadline`, arrotondati per eccesso.
func secondsLeft(_ deadline: Date?, now: Date) -> Int {
    max(Int((deadline ?? now).timeIntervalSince(now).rounded(.up)), 0)
}

/// Riquadro grande al centro di un gioco; acceso quando si festeggia.
struct Panel: ViewModifier {
    var highlighted = false

    func body(content: Content) -> some View {
        content
            .multilineTextAlignment(.center)
            .foregroundStyle(highlighted ? Theme.onHighlight : Color.primary)
            .padding(stage(40))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(highlighted ? Theme.highlight : Theme.panel(0.1), in: RoundedRectangle(cornerRadius: stage(32), style: .continuous))
    }
}

/// La domanda in grande e quanti hanno votato; alla fine chi ha vinto e i voti di tutti.
struct LikelyContent: View {
    let game: PartyPlay.State

    var body: some View {
        let total = game.votes.map(\.votes).reduce(0, +)
        if game.revealed {
            let winners = game.votes.filter { $0.votes == game.votes.first?.votes }
            VStack(alignment: .leading, spacing: stage(18)) {
                Text(game.secret ?? "").font(stageFont(.title2).bold()).lineLimit(2).minimumScaleFactor(0.7)
                if winners.isEmpty {
                    BigText(L("play.likely_none"))
                } else {
                    BigText(L(winners.count > 1 ? "play.likely_tie" : "play.likely_winner", winners.map(\.name).joined(separator: " · ")))
                }
                ScrollView {
                    VStack(spacing: stage(14)) {
                        ForEach(game.votes, id: \.name) { vote in
                            VoteBar(label: vote.name, votes: vote.votes, fraction: CGFloat(vote.votes) / CGFloat(max(total, 1)))
                                .focusable()
                        }
                    }
                }
            }
        } else {
            VStack(spacing: stage(32)) {
                Text(game.secret ?? "").font(.system(size: stage(72), weight: .bold)).lineLimit(4).minimumScaleFactor(0.5)
                // Quanti, ma non per chi: vedere i voti farebbe cambiare idea.
                Text(answersText(total, game.waiting)).font(stageFont(.title2).bold()).foregroundStyle(Theme.highlight)
            }
            .modifier(Panel())
        }
    }
}

/// La lettera e il tempo, poi la tabella delle risposte: da contestare, e alla fine con i punti.
struct CitiesContent: View {
    let game: PartyPlay.State

    var body: some View {
        if !game.voting, !game.revealed {
            HStack(alignment: .top, spacing: stage(40)) {
                Text(game.secret ?? "")
                    .font(.system(size: stage(300), weight: .heavy))
                    .foregroundStyle(Theme.onHighlight)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.highlight, in: RoundedRectangle(cornerRadius: stage(32), style: .continuous))
                VStack(alignment: .leading, spacing: stage(14)) {
                    TimelineView(.periodic(from: .now, by: 0.25)) { context in
                        let seconds = secondsLeft(game.deadline, now: context.date)
                        Text(verbatim: "\(seconds)").font(.system(size: stage(130), weight: .bold).monospacedDigit()).foregroundStyle(seconds <= 15 ? Theme.highlight : Color.primary)
                    }
                    ForEach(game.categories, id: \.self) { Text($0).font(stageFont(.title3).bold()).lineLimit(1) }
                    Spacer(minLength: 0)
                    Text(LP("play.cities_sheets", game.sheets.count)).font(stageFont(.title3)).foregroundStyle(Theme.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        } else if game.sheets.isEmpty {
            Waiting(text: L("play.cities_nobody"))
        } else {
            table
        }
    }

    private var best: Int { game.sheets.map(\.points).max() ?? 0 }

    private var headline: String {
        guard game.revealed else { return L("play.cities_contest") }
        let winners = game.sheets.filter { $0.points == best && best > 0 }
        if winners.isEmpty { return "" }
        return winners.count == 1 ? L("play.cities_winner", winners[0].name) : L("play.likely_tie", winners.map(\.name).joined(separator: " · "))
    }

    private var table: some View {
        VStack(alignment: .leading, spacing: stage(14)) {
            HStack(spacing: stage(28)) {
                Text(game.secret ?? "").font(.system(size: stage(72), weight: .heavy)).foregroundStyle(Theme.highlight)
                Text(headline).font(stageFont(.title2).bold()).foregroundStyle(game.revealed ? Theme.highlight : Color.primary).lineLimit(1).minimumScaleFactor(0.6)
            }
            HStack(spacing: stage(16)) {
                Color.clear.frame(maxWidth: .infinity, maxHeight: stage(1))
                ForEach(game.categories, id: \.self) { category in
                    Text(category).font(stageFont(.callout).bold()).foregroundStyle(Theme.secondaryText).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                }
                if game.revealed { Color.clear.frame(width: stage(90), height: stage(1)) }
            }
            .padding(.horizontal, stage(28))
            ScrollView {
                VStack(spacing: stage(10)) {
                    ForEach(Array(game.sheets.enumerated()), id: \.offset) { _, sheet in row(sheet).focusable() }
                }
            }
            // Alla fine l'ordine cambia: la lista riparte dall'alto, dal migliore.
            .id(game.revealed)
        }
    }

    private func row(_ sheet: PartyPlay.Sheet) -> some View {
        HStack(spacing: stage(16)) {
            Text(sheet.name).font(stageFont(.headline)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(sheet.answers.enumerated()), id: \.offset) { _, answer in
                VStack(alignment: .leading, spacing: stage(2)) {
                    Text(answer.text ?? "—").font(stageFont(.callout)).strikethrough(answer.text != nil && !answer.valid).lineLimit(1)
                        .foregroundStyle(answer.valid ? Color.primary : Theme.secondaryText)
                    Text(verbatim: game.revealed ? "\(answer.points)" : answer.contested > 0 ? "👎 \(answer.contested)" : " ").font(stageFont(.caption))
                        .foregroundStyle(game.revealed && answer.points > 0 ? Theme.highlight : Theme.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if game.revealed {
                Text(verbatim: "\(sheet.points)").font(stageFont(.title2).bold().monospacedDigit()).foregroundStyle(sheet.points == best ? Theme.highlight : Color.primary)
                    .frame(width: stage(90), alignment: .trailing)
            }
        }
        .padding(.horizontal, stage(28))
        .padding(.vertical, stage(12))
        .background(Theme.panel(0.12), in: RoundedRectangle(cornerRadius: stage(18), style: .continuous))
    }
}

/// Chi mima e quanto manca: la parola non si vede, è solo sul suo telefono.
struct MimeContent: View {
    let game: PartyPlay.State

    var body: some View {
        let name = game.special?.name ?? "?"
        let count = LP("play.mime_count", game.entries.count)
        if game.revealed {
            VStack(alignment: .leading, spacing: stage(18)) {
                BigText(game.entries.isEmpty ? L("play.mime_none") : "\(name): \(count)")
                if let word = game.secret { Text(L("play.mime_last", word)).font(stageFont(.title3)).foregroundStyle(Theme.secondaryText) }
                ScrollView {
                    VStack(spacing: stage(12)) {
                        ForEach(game.entries) { entry in
                            HStack(spacing: stage(20)) {
                                Text(entry.text ?? "").font(stageFont(.title3)).lineLimit(1)
                                Spacer(minLength: 0)
                                Text(entry.name ?? L("play.mime_someone")).font(stageFont(.title3).bold()).foregroundStyle(Theme.highlight).lineLimit(1)
                            }
                            .padding(.horizontal, stage(28))
                            .padding(.vertical, stage(16))
                            .background(Theme.panel(0.12), in: RoundedRectangle(cornerRadius: stage(20), style: .continuous))
                            .focusable()
                        }
                    }
                }
            }
        } else {
            HStack(spacing: stage(40)) {
                VStack(alignment: .leading, spacing: stage(14)) {
                    Text(verbatim: "🎭").font(.system(size: stage(110)))
                    Text(L("play.mime_who")).font(stageFont(.title2)).foregroundStyle(Theme.secondaryText)
                    Text(name).font(.system(size: stage(84), weight: .bold)).lineLimit(2).minimumScaleFactor(0.5)
                    Text(count).font(stageFont(.title3).bold()).foregroundStyle(Theme.highlight)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                TimelineView(.periodic(from: .now, by: 0.25)) { context in
                    let seconds = secondsLeft(game.deadline, now: context.date)
                    Text(verbatim: "\(seconds)").font(.system(size: stage(200), weight: .bold).monospacedDigit()).foregroundStyle(seconds <= 10 ? Theme.highlight : Color.primary)
                }
            }
            .modifier(Panel())
        }
    }
}

/// Chi è di turno, poi la verità o l'obbligo che gli è toccato, il giudizio degli altri e com'è finita.
struct DareContent: View {
    let game: PartyPlay.State

    var body: some View {
        let name = game.special?.name ?? "?"
        let done = game.revealed && game.passed == true
        VStack(spacing: stage(22)) {
            if let dare = game.dare {
                Text(verbatim: "\(name) · \(L(dare ? "play.dare_dare" : "play.dare_truth"))").font(stageFont(.title2).bold())
                    .foregroundStyle(done ? Theme.onHighlight : Theme.highlight).lineLimit(1)
                Text(game.secret ?? "").font(.system(size: stage(60), weight: .bold)).lineLimit(4).minimumScaleFactor(0.5)
                if game.passed == nil {
                    Text(verbatim: "👍 \(game.ayes)     👎 \(game.noes)").font(stageFont(.title).bold())
                    Text(L("play.dare_judge")).font(stageFont(.title3)).foregroundStyle(Theme.secondaryText)
                } else {
                    Text(L(done ? "play.dare_passed" : "play.dare_failed", name)).font(stageFont(.title).bold()).lineLimit(2).minimumScaleFactor(0.7)
                }
            } else {
                Text(verbatim: "🎲").font(.system(size: stage(130)))
                Text(L("play.dare_choose", name)).font(.system(size: stage(72), weight: .bold)).lineLimit(3).minimumScaleFactor(0.5)
            }
        }
        .modifier(Panel(highlighted: done))
    }
}
