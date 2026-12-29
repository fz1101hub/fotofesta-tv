import FotoFestaCore
import SwiftUI

/// Guida iniziale in tre passi, al posto della home: quali foto mostrare, accendere la festa, provare il
/// QR con il proprio telefono. Si può saltare, e rivedere dalle impostazioni.
struct GuideView: View {
    @Environment(AppModel.self) private var model
    @Namespace private var namespace
    let step: GuideStep

    #if os(tvOS)
    private static let qrSize: CGFloat = 440
    #else
    private static let qrSize: CGFloat = 240
    #endif

    var body: some View {
        ZStack(alignment: .topLeading) {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: tv(40, mac: 24)) {
                HStack {
                    Text(L("guide.step", step.rawValue + 1, GuideStep.allCases.count))
                        .font(.headline)
                        .foregroundStyle(Theme.secondaryText)
                    Spacer()
                    dots
                }
                #if os(macOS)
                // Al centro della finestra, che può essere molto più grande del contenuto.
                Spacer(minLength: 0)
                #endif
                Group {
                    switch step {
                    case .photos: photos
                    case .party: party
                    case .qr: qr
                    }
                }
                #if os(macOS)
                .frame(maxWidth: 980, alignment: .leading)
                .frame(maxWidth: .infinity)
                #endif
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            #if os(macOS)
            .controlSize(.large)
            .buttonBorderShape(.capsule)
            .padding(40)
            #endif
        }
        .focusScope(namespace)
        // Al primo passo il tasto Indietro esce dall'app, come nella home.
        .onExitCommand(perform: step == .photos ? nil : { goBack() })
    }

    private func goBack() {
        if let previous = GuideStep(rawValue: step.rawValue - 1) { model.guideTo(previous) }
    }

    /// Un punto per passo; quello in corso è più largo.
    private var dots: some View {
        HStack(spacing: tv(14, mac: 6)) {
            ForEach(GuideStep.allCases, id: \.self) { item in
                Capsule()
                    .fill(item.rawValue <= step.rawValue ? Theme.highlight : Theme.panel(0.3))
                    .frame(width: item == step ? tv(48, mac: 24) : tv(16, mac: 8), height: tv(16, mac: 8))
            }
        }
        .accessibilityHidden(true)
    }

    private var photos: some View {
        VStack(alignment: .leading, spacing: tv(30, mac: 20)) {
            ScreenTitle(title: L("guide.photos_title"), subtitle: L("guide.photos_body"), prominent: true, systemImage: "photo.on.rectangle.angled")
            CardShelf(minimum: 300) {
                ShelfCard(
                    title: L("guide.guests_title"),
                    subtitle: L("guide.guests_body"),
                    systemImage: "person.2.fill",
                    artwork: "demo_birthday.jpg"
                ) { model.guideTo(.party) }
                    .prefersDefaultFocus(true, in: namespace)
                ShelfCard(
                    title: L("home.library_title"),
                    subtitle: L("home.tile_library_body"),
                    systemImage: "icloud.fill",
                    artwork: "demo_coast.jpg"
                ) { model.openLibrary() }
                ShelfCard(
                    title: L("home.network_title"),
                    subtitle: L("home.tile_network_body"),
                    systemImage: "server.rack"
                ) { model.openNetwork() }
                if model.isGoogleConfigured {
                    ShelfCard(
                        title: L("home.google_title"),
                        subtitle: L("home.tile_google_body"),
                        systemImage: "photo.on.rectangle.angled",
                        artwork: "demo_mountains.jpg"
                    ) { model.startGoogleConnect() }
                }
            }
            Button(L("guide.skip")) { model.finishGuide() }
        }
    }

    private var party: some View {
        VStack(alignment: .leading, spacing: tv(48, mac: 24)) {
            ScreenTitle(title: L("guide.party_title"), subtitle: model.guests.active ? L("guide.party_running") : L("guide.party_body"), prominent: true, systemImage: "person.2.wave.2.fill")
            VStack(alignment: .leading, spacing: tv(22, mac: 12)) {
                StepRow(number: 1, text: L("guests.step_1"))
                StepRow(number: 2, text: L("guests.step_2"))
                StepRow(number: 3, text: L("guests.step_3"))
            }
            HStack(spacing: tv(32, mac: 8)) {
                Button { model.guideStartParty() } label: {
                    if model.guests.active {
                        Label(L("guide.next"), systemImage: "arrow.right")
                    } else {
                        Label(L("home.start_party"), systemImage: "person.2.fill")
                    }
                }
                .buttonStyle(.borderedProminent)
                .prefersDefaultFocus(true, in: namespace)
                Button(L("guide.later")) { model.finishGuide() }
                backButton
            }
        }
    }

    private var qr: some View {
        let guests = model.guests
        return HStack(alignment: .center, spacing: tv(90, mac: 32)) {
            Group {
                if let url = guests.url {
                    QRCodeView(text: url, accessibilityLabel: L("guests.qr_send"), size: Self.qrSize)
                        .clipShape(RoundedRectangle(cornerRadius: tv(28, mac: 10), style: .continuous))
                } else {
                    GuestStatus(problem: guests.problem)
                }
            }
            .frame(width: Self.qrSize + 40)
            VStack(alignment: .leading, spacing: tv(36, mac: 16)) {
                ScreenTitle(title: L("guide.qr_title"), subtitle: L("guide.qr_body"), prominent: true)
                if guests.url != nil {
                    let received = !guests.photos.isEmpty
                    Label(received ? L("guide.qr_received") : L("guide.qr_waiting"), systemImage: received ? "checkmark.circle.fill" : "hourglass")
                        .font(.title3.bold())
                        .foregroundStyle(received ? Theme.highlight : Theme.secondaryText)
                }
                HStack(spacing: tv(32, mac: 8)) {
                    Button { model.finishGuide(thenPlay: true) } label: {
                        Label(L("action.start_slideshow"), systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .prefersDefaultFocus(true, in: namespace)
                    Button(L("guide.home")) { model.finishGuide() }
                    backButton
                }
                if model.settings.essential {
                    Text(L("guide.essential_note"))
                        .font(.callout)
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, 20)
    }

    /// Sulla Apple TV si torna con il tasto del telecomando; sul Mac serve un pulsante.
    @ViewBuilder
    private var backButton: some View {
        #if os(macOS)
        Button(L("guide.back")) { goBack() }
        #endif
    }
}
