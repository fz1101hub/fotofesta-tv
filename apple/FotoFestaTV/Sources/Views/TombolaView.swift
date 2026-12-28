import FotoFestaCore
import SwiftUI

extension PartyTombola.Prize {
    /// Nome del premio nella lingua dell'app.
    var title: String {
        switch self {
        case .ambo: L("tombola.prize_ambo")
        case .terno: L("tombola.prize_terno")
        case .quaterna: L("tombola.prize_quaterna")
        case .cinquina: L("tombola.prize_cinquina")
        case .tombola: L("tombola.prize_tombola")
        }
    }
}

/// Tombola: il tabellone da 1 a 90, l'ultimo numero in grande e i premi con chi li ha vinti.
struct TombolaView: View {
    @Environment(AppModel.self) private var model
    @State private var auto = false
    @State private var restarting = false
    /// Il pulsante principale resta sotto al telecomando anche quando cambia.
    @FocusState private var mainFocused: Bool

    private var partyOn: Bool { model.guests.active && model.guests.url != nil }
    private var tombola: PartyTombola.State? { model.guests.tombola }
    private var ready: Bool { (tombola?.cards ?? 0) > 0 }

    private var subtitle: String {
        guard partyOn else { return L("games.poll_unavailable") }
        guard let tombola else { return L("play.body_tombola") }
        if tombola.finished { return L("tombola.over") }
        let playing = L("tombola.in_play", tombola.players, tombola.cards)
        return tombola.drawn.isEmpty ? playing : L("tombola.drawn", tombola.drawn.count) + "  ·  " + playing
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .top, spacing: 40) {
                    ScreenTitle(title: L("play.title_tombola"), subtitle: subtitle)
                    Spacer(minLength: 0)
                    // Anche senza festa: le descrizioni si preparano prima.
                    Button { model.path.append(.tombolaCalls) } label: { Label(L("tombola.calls_button"), systemImage: "pencil") }
                }
                .focusSection()
                if partyOn {
                    HStack(alignment: .top, spacing: 40) {
                        board.frame(maxWidth: .infinity, maxHeight: .infinity)
                        side.frame(width: 440)
                    }
                    buttons
                }
                Spacer(minLength: 0)
            }
        }
        // Estrazione automatica: riparte a ogni numero; dopo una vincita c'è il tempo di festeggiare.
        .task(id: "\(auto)-\(tombola?.drawn.count ?? 0)") {
            guard auto, ready, let tombola, !tombola.finished else { return }
            let won = tombola.wins.last.map { $0.number == tombola.drawn.last } ?? false
            try? await Task.sleep(for: .seconds(won ? 12 : 6))
            guard !Task.isCancelled else { return }
            model.drawTombola()
        }
        .task(id: restarting) {
            guard restarting else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { restarting = false }
        }
        .onChange(of: tombola?.finished) { _, finished in
            if finished == true { auto = false }
            mainFocused = true
        }
    }

    @ViewBuilder
    private var board: some View {
        if let tombola {
            if ready { TombolaBoard(drawn: tombola.drawn) } else { TombolaNote(text: L("tombola.empty")) }
        } else {
            TombolaNote(text: L("tombola.intro"))
        }
    }

    @ViewBuilder
    private var side: some View {
        VStack(spacing: 20) {
            if let last = tombola?.drawn.last {
                LastNumber(number: last, call: model.tombolaCall(last).name, before: Array((tombola?.drawn ?? []).dropLast().suffix(4).reversed()))
            }
            if tombola?.drawn.isEmpty != false, let url = model.guests.url {
                PartyQRPanel(url: url, text: L("tombola.scan"))
            } else if let tombola {
                Prizes(tombola: tombola)
            }
        }
    }

    private var buttons: some View {
        HStack(spacing: 24) {
            if let tombola, !tombola.finished {
                Button(L("tombola.draw")) { model.drawTombola() }.focused($mainFocused)
                Button(auto ? L("tombola.auto_stop") : L("tombola.auto")) { auto.toggle() }.disabled(!ready)
            } else {
                Button(tombola == nil ? L("tombola.start") : L("tombola.again")) { model.startTombola() }.focused($mainFocused)
            }
            if let tombola {
                Button { model.toggleGameVoice() } label: {
                    SwitchLabel(title: L("tombola.voice"), systemImage: model.gameVoice ? "speaker.wave.2.fill" : "speaker.slash.fill", on: model.gameVoice)
                }
                .tint(model.gameVoice ? Theme.highlight : nil)
                if !tombola.drawn.isEmpty, !tombola.finished {
                    Button(restarting ? L("tombola.restart_confirm") : L("tombola.restart")) {
                        if restarting {
                            auto = false
                            model.startTombola()
                        }
                        restarting.toggle()
                    }
                }
            }
        }
    }
}

private struct TombolaNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.title3)
            .multilineTextAlignment(.center)
            .padding(48)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(white: 0.12), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

/// I novanta numeri, dieci per riga come sul tabellone di cartone: accesi quelli usciti, in evidenza l'ultimo.
private struct TombolaBoard: View {
    let drawn: [Int]

    var body: some View {
        let out = Set(drawn)
        VStack(spacing: 8) {
            ForEach(0..<9, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(1...10, id: \.self) { column in
                        cell(row * 10 + column, hit: out.contains(row * 10 + column))
                    }
                }
            }
        }
    }

    private func cell(_ number: Int, hit: Bool) -> some View {
        let last = number == drawn.last
        return Text("\(number)")
            .font(.system(size: 30, weight: hit ? .black : .medium, design: .rounded))
            .foregroundStyle(last ? Color.black : (hit ? Theme.onHighlight : Theme.secondaryText))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(last ? Color.white : (hit ? Theme.highlight : Color(white: 0.12)), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct LastNumber: View {
    let number: Int
    let call: String?
    let before: [Int]

    var body: some View {
        VStack(spacing: 4) {
            Text("\(number)").font(.system(size: 120, weight: .black, design: .rounded)).lineLimit(1)
            if let call { Text(call).font(.headline).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center) }
            if !before.isEmpty { Text(before.map(String.init).joined(separator: "  ·  ")).font(.callout) }
        }
        .foregroundStyle(Theme.onHighlight)
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(Theme.highlight, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

/// I cinque premi: quelli presi con chi li ha vinti, quello in palio in evidenza.
private struct Prizes: View {
    let tombola: PartyTombola.State

    var body: some View {
        VStack(spacing: 10) {
            ForEach(PartyTombola.Prize.allCases, id: \.self) { prize in
                let win = tombola.wins.first { $0.prize == prize }
                HStack(spacing: 12) {
                    Text(prize.title)
                        // Il nome del premio si legge sempre intero; se i vincitori sono tanti si accorciano loro.
                        .layoutPriority(1)
                        .foregroundStyle(win != nil ? Color.primary : (prize == tombola.next ? Theme.highlight : Theme.secondaryText))
                    Spacer(minLength: 0)
                    if let win {
                        Text(win.names.joined(separator: " · ")).foregroundStyle(Theme.highlight)
                    } else if prize == tombola.next {
                        Image(systemName: "ticket.fill").foregroundStyle(Theme.highlight)
                    }
                }
                .font(.callout.weight(.semibold))
                .lineLimit(1)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(Color(white: 0.12), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
