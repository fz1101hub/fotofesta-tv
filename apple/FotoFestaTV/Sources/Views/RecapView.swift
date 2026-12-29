import AVFoundation
import FotoFestaCore
import SwiftUI
#if os(macOS)
import UniformTypeIdentifiers
#endif

/// Video ricordo: si sceglie la durata, l'app lo monta mentre la festa va avanti, e alla fine un QR lo
/// fa guardare e scaricare sui telefoni.
struct RecapView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var namespace
    @State private var long = false
    @State private var music = true
    @State private var watching = false
    #if os(macOS)
    @State private var saving = false
    #endif

    var body: some View {
        let recap = model.guests.recap
        ZStack(alignment: .topLeading) {
            Theme.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: pageSpacing) {
                switch recap.state {
                case .none:
                    ScreenTitle(title: L("recap.title"), subtitle: L("recap.body"), systemImage: "film.stack.fill")
                    setup(failure: nil)
                case let .failed(problem):
                    ScreenTitle(title: L("recap.title"), subtitle: L("recap.body"), systemImage: "film.stack.fill")
                    setup(failure: problem)
                case let .working(percent):
                    ScreenTitle(title: L("recap.title"), subtitle: L("recap.body"), systemImage: "film.stack.fill")
                    working(percent)
                case let .ready(url, seconds, bytes):
                    ScreenTitle(title: L("recap.title"), subtitle: nil)
                    ready(url: url, seconds: seconds, bytes: bytes)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .focusScope(namespace)
        #if os(tvOS)
        .fullScreenCover(isPresented: $watching) { player }
        #else
        .sheet(isPresented: $watching) { player.frame(minWidth: 960, minHeight: 540) }
        .fileExporter(isPresented: $saving, document: RecapDocument(url: recap.file.value), contentType: .mpeg4Movie, defaultFilename: "FotoFesta.mp4") { result in
            if case .failure = result { model.showMessage(L("message.export_failed")) } else { model.showMessage(L("recap.saved")) }
        }
        #endif
        // Una foto tolta mentre si guarda: il video non c'è più.
        .onChange(of: recap.state) { _, state in
            if case .ready = state { return }
            watching = false
        }
    }

    @ViewBuilder
    private var player: some View {
        if let url = model.guests.recap.file.value {
            RecapPlayer(url: url) { watching = false }
        }
    }

    @ViewBuilder
    private func setup(failure: PartyRecap.Problem?) -> some View {
        VStack(alignment: .leading, spacing: tv(28, mac: 12)) {
            if let failure {
                Label(text(for: failure), systemImage: "exclamationmark.triangle.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.highlight)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let obstacle = model.recapObstacle {
                Text(obstacle)
                    .font(.title3)
                    .fixedSize(horizontal: false, vertical: true)
                    .passiveScreen()
            } else {
                #if os(macOS)
                Picker(L("recap.length"), selection: $long) {
                    Text(L("recap.length_short")).tag(false)
                    Text(L("recap.length_long")).tag(true)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                Toggle(L("recap.music"), isOn: $music)
                #else
                Button { long.toggle() } label: { row(L("recap.length"), long ? L("recap.length_long") : L("recap.length_short")) }
                Button { music.toggle() } label: { row(L("recap.music"), music ? L("recap.on") : L("recap.off")) }
                #endif
                Button { model.createRecap(length: long ? .long : .short, music: music, still: reduceMotion) } label: {
                    Label(L("recap.create"), systemImage: "film.stack.fill")
                }
                .buttonStyle(.borderedProminent)
                .prefersDefaultFocus(true, in: namespace)
                .padding(.top, 12)
            }
        }
        .frame(maxWidth: tv(1100, mac: 560), alignment: .leading)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: 40)
            Text(value).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func working(_ percent: Int) -> some View {
        VStack(alignment: .leading, spacing: tv(32, mac: 12)) {
            HStack {
                Text(L("recap.working")).font(.title2.bold())
                Spacer(minLength: 40)
                Text("\(percent)%").font(.title2.bold()).monospacedDigit().foregroundStyle(Theme.highlight)
            }
            ProgressView(value: Double(percent), total: 100).tint(Theme.highlight)
            Text(L("recap.working_body"))
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Button(L("action.cancel")) { model.guests.recap.clear() }
        }
        .frame(maxWidth: tv(1100, mac: 560), alignment: .leading)
    }

    private func ready(url: URL, seconds: Int, bytes: Int) -> some View {
        HStack(alignment: .center, spacing: tv(90, mac: 28)) {
            if let page = model.guests.url {
                QRCodeView(text: page.replacingOccurrences(of: "/?k=", with: "/recap?k="), accessibilityLabel: L("recap.qr"), size: tv(480, mac: 240))
                    .clipShape(RoundedRectangle(cornerRadius: tv(28, mac: 10), style: .continuous))
            }
            VStack(alignment: .leading, spacing: tv(30, mac: 12)) {
                Text(L("recap.ready")).font(.title.bold())
                Text(L("recap.ready_body"))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L("recap.details", String(format: "%d:%02d", seconds / 60, seconds % 60), max(1, bytes / 1_000_000)))
                    .font(.headline)
                    .foregroundStyle(Theme.highlight)
                HStack(spacing: tv(32, mac: 8)) {
                    Button { watching = true } label: { Label(L("recap.watch"), systemImage: "play.fill") }
                        .buttonStyle(.borderedProminent)
                        .prefersDefaultFocus(true, in: namespace)
                    #if os(macOS)
                    Button { saving = true } label: { Label(L("recap.save"), systemImage: "square.and.arrow.down") }
                    #endif
                    Button { model.guests.recap.clear() } label: { Label(L("recap.again"), systemImage: "arrow.clockwise") }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func text(for problem: PartyRecap.Problem) -> String {
        switch problem {
        case .space: L("recap.failed_space")
        case .encoder: L("recap.failed")
        case .photoRemoved: L("recap.removed")
        }
    }
}

/// Il video a tutto schermo: si chiude da solo alla fine, con Indietro o con Esc.
private struct RecapPlayer: View {
    let url: URL
    let onClose: () -> Void
    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let player { PlayerLayerView(player: player, fill: false).ignoresSafeArea() }
        }
        .passiveScreen()
        #if os(tvOS)
        .onExitCommand(perform: onClose)
        .onPlayPauseCommand { togglePlay() }
        #else
        .contentShape(Rectangle())
        .onTapGesture { togglePlay() }
        .overlay(alignment: .topTrailing) {
            Button(L("recap.close"), action: onClose).keyboardShortcut(.cancelAction).padding(20)
        }
        #endif
        .onAppear {
            let player = AVPlayer(url: url)
            self.player = player
            player.play()
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)) { notification in
            if let item = notification.object as? AVPlayerItem, item === player?.currentItem { onClose() }
        }
    }

    private func togglePlay() {
        guard let player else { return }
        if player.rate == 0 { player.play() } else { player.pause() }
    }
}

#if os(macOS)
/// Il video da salvare sul Mac con il pannello di sistema.
private struct RecapDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.mpeg4Movie]
    let url: URL?

    init(url: URL?) { self.url = url }

    init(configuration: ReadConfiguration) throws { url = nil }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        guard let url else { throw CocoaError(.fileNoSuchFile) }
        return try FileWrapper(url: url, options: .immediate)
    }
}
#endif
