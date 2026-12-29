import FotoFestaCore
import SwiftUI

/// Colori della festa: quello scelto dalla regia ("#RRGGBB") passa davanti a quelli del tema.
func eventColors(_ hex: String?, theme: PartyTheme) -> [Color] {
    let colors = theme.colors.map { Color(hex: $0) }
    guard let hex, PartySetup.validColor(hex), let value = UInt32(hex.dropFirst(), radix: 16) else { return colors }
    return [Color(hex: value)] + colors.dropFirst()
}

/// Logo dell'evento come immagine, riletto solo quando cambia (`stamp`).
struct EventLogo: View {
    let stamp: Int
    let load: () -> Data?
    @State private var image: PlatformImage?

    var body: some View {
        // Non un Group: finché è vuoto non comparirebbe, e il caricamento non partirebbe mai.
        ZStack {
            if let image {
                Image(platformImage: image).resizable().scaledToFit()
            }
        }
        .task(id: stamp) { image = load().flatMap { PlatformImage(data: $0) } }
    }
}

/// Cornice dell'evento sullo slideshow: una fascia in alto con logo e nome, o un bordo del colore
/// dell'evento con il nome in basso, da solo o con i simboli del tema agli angoli.
struct EventFrameOverlay: View {
    let style: FrameStyle
    let brand: PartySetup.Brand
    let theme: PartyTheme
    let loadLogo: () -> Data?

    var body: some View {
        let colors = eventColors(brand.accent, theme: theme)
        let accent = colors[0]
        switch style {
        case .none:
            EmptyView()
        case .band:
            if !brand.name.isEmpty || brand.hasLogo {
                HStack(spacing: stage(24)) {
                    if brand.hasLogo { EventLogo(stamp: brand.logoStamp, load: loadLogo).frame(height: stage(70)) }
                    if !brand.name.isEmpty { Text(brand.name).font(stageFont(.title2).bold()).lineLimit(1) }
                }
                .padding(.horizontal, stage(36))
                .padding(.vertical, stage(14))
                .background(accent.opacity(0.85), in: Capsule())
                .foregroundStyle(.white)
                // Ai lati c'è l'orologio: un nome lungo finisce prima.
                .padding(.horizontal, stage(260))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, stage(40))
                .allowsHitTesting(false)
            }
        case .border, .theme:
            ZStack(alignment: .bottom) {
                Rectangle().strokeBorder(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: stage(28))
                if style == .theme {
                    // Decorazione: non si legge ad alta voce.
                    corners.accessibilityHidden(true)
                }
                if !brand.name.isEmpty || brand.hasLogo {
                    HStack(spacing: stage(18)) {
                        if brand.hasLogo { EventLogo(stamp: brand.logoStamp, load: loadLogo).frame(height: stage(54)) }
                        if !brand.name.isEmpty { Text(brand.name).font(stageFont(.headline).bold()).lineLimit(1) }
                    }
                    .padding(.horizontal, stage(28))
                    .padding(.vertical, stage(10))
                    .background(accent, in: Capsule())
                    .foregroundStyle(Theme.onHighlight)
                    .padding(.bottom, stage(8))
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }

    private var corners: some View {
        let places: [(Alignment, Double)] = [(.topLeading, -14), (.topTrailing, 14), (.bottomTrailing, -14), (.bottomLeading, 14)]
        return ZStack {
            ForEach(places.indices, id: \.self) { index in
                Text(theme.symbols[index % theme.symbols.count])
                    .font(.system(size: stage(76)))
                    .rotationEffect(.degrees(places[index].1))
                    .padding(stage(16))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: places[index].0)
            }
        }
    }
}

/// Sponsor tra le foto: ogni `every` cambi di foto uno sponsor a tutto schermo per qualche secondo, a turno.
struct SponsorOverlay: View {
    let tick: Int
    let every: Int
    let sponsors: [String]
    let load: (String) -> Data?
    @State private var shown: PlatformImage?

    private static let screenTime: Duration = .seconds(6)

    var body: some View {
        ZStack {
            if let shown {
                Color.black.ignoresSafeArea()
                Image(platformImage: shown).resizable().scaledToFit().padding(stage(80))
                Text(L("sponsor.thanks")).font(stageFont(.headline)).foregroundStyle(Theme.secondaryText)
                    .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, stage(30))
            }
        }
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.5), value: shown != nil)
        .task(id: tick) {
            guard every > 0, !sponsors.isEmpty, tick > 0, tick % every == 0 else { return }
            let id = sponsors[(tick / every - 1) % sponsors.count]
            guard let data = load(id), let image = PlatformImage(data: data) else { return }
            shown = image
            try? await Task.sleep(for: Self.screenTime)
            shown = nil
        }
    }
}

/// Il prossimo momento della scaletta, se manca meno di mezz'ora.
struct ScheduleBadge: View {
    let schedule: [PartySetup.Slot]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: context.date)
            let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            if let next = schedule.first(where: { $0.minuteOfDay >= minute && $0.minuteOfDay - minute <= 30 }) {
                VStack(alignment: .leading, spacing: stage(4)) {
                    Text((next.minuteOfDay == minute ? L("schedule.now") : L("schedule.soon")).uppercased())
                        .font(stageFont(.caption).bold()).foregroundStyle(Theme.secondaryText)
                    Text("\(next.time) · \(next.title)").font(stageFont(.headline)).lineLimit(2)
                }
                .padding(.horizontal, stage(22))
                .padding(.vertical, stage(12))
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: stage(18), style: .continuous))
            }
        }
        .allowsHitTesting(false)
    }
}

/// Margini dello schermo per i proiettori e le TV che tagliano i bordi.
struct ScreenMargin: ViewModifier {
    let percent: Int

    func body(content: Content) -> some View {
        content.scaleEffect(1 - CGFloat(percent) * 2 / 100)
    }
}

/// La "festa rivale": ogni `every` foto arriva, per gioco, un messaggio di sfida da una festa che
/// non esiste. Messaggi pronti, a turno.
struct RivalPartyOverlay: View {
    let tick: Int
    @State private var message: String?
    private static let every = 30
    private static let messages = [
        L("rival.1"), L("rival.2"), L("rival.3"), L("rival.4"), L("rival.5"), L("rival.6"), L("rival.7"), L("rival.8"),
    ]

    var body: some View {
        ZStack {
            if let message {
                HStack(spacing: stage(18)) {
                    Text("📡").font(stageFont(.largeTitle))
                    VStack(alignment: .leading, spacing: stage(4)) {
                        Text(L("rival.from").uppercased()).font(stageFont(.caption).bold()).foregroundStyle(Color(hex: 0xFF4F9A))
                        Text(message).font(stageFont(.title3).bold())
                    }
                }
                .padding(.horizontal, stage(26))
                .padding(.vertical, stage(16))
                .frame(maxWidth: stage(820))
                .background(Color(hex: 0x1B1E25).opacity(0.95), in: RoundedRectangle(cornerRadius: stage(20), style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: stage(20), style: .continuous).strokeBorder(Color(hex: 0xFF4F9A), lineWidth: stage(3)))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.top, stage(40))
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.5), value: message)
        .task(id: tick / Self.every) {
            guard tick > 0, tick % Self.every == 0 else { return }
            message = Self.messages[(tick / Self.every - 1) % Self.messages.count]
            try? await Task.sleep(for: .seconds(9))
            message = nil
        }
    }
}

/// La TV che si annoia: senza foto nuove dagli invitati da dieci minuti, ogni tre minuti compare per
/// mezzo minuto un invito a mandarne una.
struct BoredOverlay: View {
    let lastPhoto: Date?
    @State private var since = Date()
    private static let after: TimeInterval = 10 * 60
    private static let cycle: TimeInterval = 3 * 60
    private static let shown: TimeInterval = 30

    var body: some View {
        TimelineView(.periodic(from: .now, by: 10)) { context in
            let quiet = context.date.timeIntervalSince(max(lastPhoto ?? .distantPast, since))
            let visible = quiet >= Self.after && (quiet - Self.after).truncatingRemainder(dividingBy: Self.cycle) < Self.shown
            ZStack {
                if visible {
                    HStack(spacing: stage(16)) {
                        Text("🥱").font(.system(size: stage(60)))
                        VStack(alignment: .leading, spacing: stage(4)) {
                            Text(L("bored.title")).font(stageFont(.title3).bold())
                            Text(L("bored.body", Int(quiet / 60))).font(stageFont(.callout)).foregroundStyle(Theme.secondaryText)
                        }
                    }
                    .padding(.horizontal, stage(24))
                    .padding(.vertical, stage(16))
                    .frame(maxWidth: stage(680))
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: stage(20), style: .continuous))
                    .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.6), value: visible)
        }
        .allowsHitTesting(false)
    }
}

/// Panoramica a tutta altezza che scorre da sinistra a destra durante la permanenza della foto,
/// invece di restare una striscia sottile al centro. Compare sopra la foto intera quando è pronta.
struct PanoramaOverlay: View {
    let photo: Photo
    let playing: Bool
    let seconds: Int
    @State private var image: PlatformImage?
    @State private var aspect: CGFloat = 0
    @State private var progress: CGFloat = 0

    /// Da questo rapporto larghezza/altezza in su la foto è una panoramica e scorre.
    static let minAspect: CGFloat = 2.2
    /// Oltre questo rapporto la panoramica si taglia ai lati.
    private static let maxAspect: CGFloat = 4

    var body: some View {
        GeometryReader { geometry in
            if let image {
                let width = geometry.size.height * min(aspect, Self.maxAspect)
                let travel = max(width - geometry.size.width, 0)
                Image(platformImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: geometry.size.height)
                    .offset(x: -travel * progress)
                    .frame(width: geometry.size.width, height: geometry.size.height, alignment: .leading)
                    .clipped()
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .animation(.easeIn(duration: 0.6), value: image != nil)
        .task(id: photo.id) {
            guard let loaded = await ImageLoader.shared.image(for: photo, maxPixelSize: 3840),
                  let cgImage = loaded.platformCGImage, cgImage.height > 0 else { return }
            let ratio = CGFloat(cgImage.width) / CGFloat(cgImage.height)
            guard ratio >= Self.minAspect else { return }
            aspect = ratio
            image = loaded
        }
        .onChange(of: image != nil && playing) { _, run in
            guard run, progress == 0 else { return }
            withAnimation(.easeInOut(duration: Double(max(seconds, 1)))) { progress = 1 }
        }
    }
}
