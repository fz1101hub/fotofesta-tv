#if os(macOS)
import FotoFestaCore
import SwiftUI

/// Foto degli invitati sul Mac: prima della festa come funziona e il pulsante per accenderla; durante, il
/// QR, le ultime foto arrivate e tutto ciò che si può fare.
struct MacGuestsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            if model.guests.active { inProgress } else { intro }
        }
        .navigationTitle(L("home.tile_guests_title"))
        .navigationSubtitle(model.guests.active ? model.guestStats : "")
    }

    private var intro: some View {
        VStack(spacing: 24) {
            VStack(spacing: 10) {
                Image(systemName: "person.2.wave.2.fill")
                    .font(.system(size: 56))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text(L("guests.title")).font(.largeTitle.bold())
                Text(L("guests.same_network")).foregroundStyle(.secondary)
            }
            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    StepRow(number: 1, text: L("guests.step_1"))
                    StepRow(number: 2, text: L("guests.step_2"))
                    StepRow(number: 3, text: L("guests.step_3"))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
            }
            HStack(spacing: 10) {
                // Due minuti con telefoni finti, per provare schermo e audio prima della festa.
                Button { model.startRehearsal() } label: { Label(L("guests.rehearsal"), systemImage: "theatermasks") }
                Button { model.startGuestParty() } label: { Label(L("home.start_party"), systemImage: "party.popper") }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
            VStack(spacing: 8) {
                Text(L(model.guests.keepHistory && !model.guests.noTraces ? "guests.history_note" : "guests.intro"))
                Text(L("guests.airplay_tip"))
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: 520)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
    }

    private var inProgress: some View {
        let guests = model.guests
        return VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .top, spacing: 24) {
                SendPanel(guests: guests)
                    .frame(width: guests.wifi == nil ? 260 : 380)
                    .padding(16)
                    .background(Theme.panel(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 10) {
                        Button { model.play() } label: { Label(L("action.start_slideshow"), systemImage: "play.fill") }
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)
                        Button { model.confirmsEnd = true } label: { Text(L("mac.end_party")) }
                    }
                    .controlSize(.large)
                    if model.recentGuestPhotos.isEmpty {
                        Text(L("mac.waiting_photos")).foregroundStyle(.secondary)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 130, maximum: 220), spacing: 10)], alignment: .leading, spacing: 10) {
                            ForEach(model.recentGuestPhotos) { photo in
                                PhotoImage(photo: photo, fitMode: .crop, maxPixelSize: 500, placeholder: false)
                                    .aspectRatio(16 / 9, contentMode: .fit)
                                    .background(Theme.panel(0.15))
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                    }
                    if let pin = guests.hostPIN {
                        VStack(alignment: .leading, spacing: 4) {
                            // Il PIN si legge a gruppi di tre, come un codice di verifica.
                            Text(L("host.pin", "\(pin.prefix(3)) \(pin.suffix(3))")).font(.headline).textSelection(.enabled)
                            Text(L("host.pin_hint")).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            LazyVGrid(columns: hubColumns, spacing: hubSpacing) {
                if !model.pendingGuestPhotos.isEmpty {
                    link(.guestReview, LP("guests.approve_photos", model.pendingGuestPhotos.count), L("mac.review_body"), "checkmark.circle")
                }
                if !guests.messages.isEmpty || !guests.pendingMessages.isEmpty {
                    link(.guestbook, guests.pendingMessages.isEmpty ? L("guestbook.title") : LP("guestbook.approve", guests.pendingMessages.count), L("mac.guestbook_body"), "book")
                }
                link(.announce, L("guests.announce"), L("announce.body"), "megaphone")
                if model.approvedGuestCount > 0 {
                    link(.awards, L("guests.awards"), L("mac.awards_body"), "trophy")
                }
                link(.door, L("door.button"), L("door.subtitle"), "door.left.hand.open")
                link(.phoneWall, L("phone_wall.button"), L("mac.phone_wall_body"), "rectangle.split.3x1")
                if !guests.developed {
                    Button { model.develop() } label: {
                        HubTileLabel(title: LP("guests.develop", guests.shotsTaken), text: L("mac.develop_body"), systemImage: "camera.aperture")
                    }
                    .cardButtonStyle()
                }
            }
        }
    }

    private func link(_ route: Route, _ title: String, _ text: String, _ image: String) -> some View {
        NavigationLink(value: route) { HubTileLabel(title: title, text: text, systemImage: image) }
            .cardButtonStyle()
    }
}
#endif
