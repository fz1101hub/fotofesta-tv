import FotoFestaCore
import SwiftUI

extension PastParty {
    /// Il giorno in cui è cominciata: una festa finita alle due di notte è della sera prima.
    var day: String { startedAt.formatted(date: .long, time: .omitted) }

    /// Nome della festa, o la sua data se non ne aveva uno.
    var displayName: String { name.isEmpty ? L("history.untitled", day) : name }

    var counts: String {
        var parts = [LP("awards.photo_count", shots.count)]
        if !messages.isEmpty { parts.append(LP("guestbook.count", messages.count)) }
        return parts.joined(separator: " · ")
    }
}

/// Feste passate rimaste sul dispositivo, dalla più recente.
struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let parties = model.guests.pastParties
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 40) {
                    ScreenTitle(title: L("history.title"), subtitle: L(parties.isEmpty ? "history.empty" : "history.body"))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 420, maximum: 520), spacing: 48)], alignment: .leading, spacing: 48) {
                        ForEach(parties) { party in
                            Button { model.path.append(.pastParty(party.id)) } label: { card(party) }
                                .cardButtonStyle()
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 20)
            }
            .scrollClipDisabled()
        }
    }

    private func card(_ party: PastParty) -> some View {
        ZStack(alignment: .bottomLeading) {
            Color(white: 0.16)
            if let cover = party.cover {
                PhotoImage(photo: cover, fitMode: .crop, maxPixelSize: 900, placeholder: false).accessibilityHidden(true)
            }
            LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 6) {
                Text(party.displayName).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                Text(party.counts).font(.caption).foregroundStyle(Theme.secondaryText).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            .padding(28)
        }
        .frame(width: 420, height: 236)
        .clipped()
        .accessibilityElement(children: .combine)
    }
}

/// Una festa passata: slideshow delle sue foto, classifiche e dediche.
struct PastPartyView: View {
    @Environment(AppModel.self) private var model
    @State private var confirming = false
    let id: String

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if let party = model.guests.pastParties.first(where: { $0.id == id }) { content(party) }
        }
        .confirmationDialog(L("history.delete"), isPresented: $confirming, titleVisibility: .visible) {
            Button(L("history.delete"), role: .destructive) { model.deletePastParty(id) }
            Button(L("action.cancel"), role: .cancel) {}
        }
    }

    private func content(_ party: PastParty) -> some View {
        VStack(alignment: .leading, spacing: 36) {
            ScreenTitle(title: party.displayName, subtitle: party.name.isEmpty ? party.counts : "\(party.day) · \(party.counts)")
            HStack(spacing: 24) {
                if !party.shots.isEmpty {
                    Button { model.playPastParty(party) } label: { Label(L("history.play"), systemImage: "play.fill") }
                }
                Button { confirming = true } label: { Label(L("history.delete"), systemImage: "trash") }
            }
            ScrollView {
                HStack(alignment: .top, spacing: 40) {
                    let tables = [("history.photographers", party.photographers), ("history.quiz", party.quiz), ("history.coins", party.coins)]
                        .filter { !$0.1.isEmpty }
                    if !tables.isEmpty {
                        VStack(alignment: .leading, spacing: 24) {
                            ForEach(tables, id: \.0) { title, ranks in ranking(L(title), ranks).modifier(ReadableRow()) }
                        }
                    }
                    if !party.messages.isEmpty {
                        VStack(alignment: .leading, spacing: 24) {
                            ForEach(party.messages.indices, id: \.self) { index in
                                message(party.messages[index]).modifier(ReadableRow())
                            }
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .scrollClipDisabled()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func ranking(_ title: String, _ ranks: [PastParty.Rank]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).foregroundStyle(Theme.highlight)
            ForEach(ranks.prefix(5).indices, id: \.self) { index in
                HStack {
                    Text("\(index + 1). \(ranks[index].name)").lineLimit(1)
                    Spacer()
                    Text("\(ranks[index].points)").foregroundStyle(Theme.secondaryText).monospacedDigit()
                }
            }
        }
    }

    private func message(_ message: PastParty.Message) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message.name ?? L("guestbook.anonymous")).font(.headline).foregroundStyle(Theme.secondaryText)
            Text(message.text).font(.title3).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Riquadro da leggere di un elenco più lungo dello schermo: su Apple TV prende il fuoco solo per farlo
/// scorrere con il telecomando, e un bordo bianco dice dove si è arrivati.
private struct ReadableRow: ViewModifier {
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(28)
            .background(Color(white: 0.1), in: shape)
            #if os(tvOS)
            .overlay(shape.stroke(focused ? Color.white : .clear, lineWidth: 4))
            .focusable()
            .focused($focused)
            #endif
    }
}
