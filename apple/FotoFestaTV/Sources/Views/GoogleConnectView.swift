import FotoFestaCore
import SwiftUI

struct GoogleConnectView: View {
    @Environment(AppModel.self) private var model
    private let qrSize = tv(360, mac: 220)

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: tv(40, mac: 16)) {
                SourceHeader(kicker: L("google.kicker"), title: L("google.title"), subtitle: L("google.subtitle"), systemImage: "photo.stack.fill")
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    #if os(tvOS)
                    .padding(48)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
                    #endif
            }
            .padding(tv(80, mac: 0))
        }
        .onExitCommand { cancel() }
        // Se la schermata si chiude in altro modo (Menu senza elementi a fuoco), il collegamento non
        // deve proseguire in background e sostituire più tardi le foto.
        .onDisappear {
            if case .working = model.googleState { model.cancelGoogleConnect() }
        }
    }

    private func cancel() {
        model.cancelGoogleConnect()
        model.goBack()
    }

    /// Pulsante a fuoco durante l'attesa: senza un elemento focalizzabile il tasto Menu non arriva qui.
    private var cancelButton: some View {
        Button(L("action.cancel")) { cancel() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.googleState {
        case .idle, .working(nil):
            VStack(spacing: tv(24, mac: 12)) {
                ProgressView()
                Text(L("google.preparing")).font(.title3)
                cancelButton
            }
        case let .working(.waitingForAuthorization(url, _)?):
            HStack(spacing: tv(64, mac: 28)) {
                QRCodeView(text: url, accessibilityLabel: L("google.qr_authorize"), size: qrSize)
                VStack(alignment: .leading, spacing: tv(20, mac: 10)) {
                    Text(L("google.step_scan")).font(.title2.bold())
                    Text(L("google.phone_steps"))
                    Text(L("google.same_network")).font(.callout).foregroundStyle(Theme.secondaryText)
                    Text(L("google.scope_note")).font(.callout).foregroundStyle(Theme.secondaryText)
                    ProgressView()
                    cancelButton
                }
            }
        case let .working(.waitingForPhotos(pickerURI)?):
            HStack(spacing: tv(64, mac: 28)) {
                QRCodeView(text: pickerURI, accessibilityLabel: L("google.qr_pick"), size: qrSize)
                VStack(alignment: .leading, spacing: tv(20, mac: 10)) {
                    Text(L("google.step_pick")).font(.title2.bold())
                    Text(L("google.pick_instructions"))
                    Text(L("google.pick_hint")).font(.callout).foregroundStyle(Theme.secondaryText)
                    ProgressView()
                    cancelButton
                }
            }
        case let .failed(message):
            VStack(spacing: tv(24, mac: 12)) {
                Text(L("google.unavailable")).font(.title2.bold())
                Text(message).foregroundStyle(Theme.secondaryText).multilineTextAlignment(.center)
                HStack(spacing: tv(32, mac: 8)) {
                    Button(L("action.retry")) { model.startGoogleConnect() }
                    cancelButton
                }
            }
        case let .complete(count, expiresAt):
            VStack(spacing: tv(24, mac: 12)) {
                Text(L("google.photos_ready", count)).font(.largeTitle.bold())
                Text(L("google.complete_body")).foregroundStyle(Theme.secondaryText).multilineTextAlignment(.center)
                Text(L("google.streaming_note")).font(.callout).foregroundStyle(Theme.secondaryText).multilineTextAlignment(.center)
                if let expiresAt {
                    Text(L("google.available_until", expiresAt.formatted(date: .abbreviated, time: .shortened)))
                        .font(.callout.weight(.semibold))
                }
                Button {
                    model.play()
                } label: {
                    Label(L("action.start_slideshow"), systemImage: "play.fill")
                }
            }
        }
    }
}
