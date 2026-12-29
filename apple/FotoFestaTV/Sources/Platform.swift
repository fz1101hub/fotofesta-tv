import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// Le poche differenze fra Apple TV e Mac stanno qui: il resto delle schermate è lo stesso codice.

#if canImport(UIKit)
typealias PlatformImage = UIImage

extension UIImage {
    /// Pixel della foto, per calcolare il peso nella cache e ritagliare i pezzi del puzzle.
    var platformCGImage: CGImage? { cgImage }
}

extension Image {
    init(platformImage: PlatformImage) { self.init(uiImage: platformImage) }
}
#else
typealias PlatformImage = NSImage

extension NSImage {
    /// Immagine grande quanto i pixel (con `.zero` AppKit usa la misura del CGImage).
    convenience init(cgImage: CGImage) {
        self.init(cgImage: cgImage, size: .zero)
    }

    /// Pixel della foto, per calcolare il peso nella cache e ritagliare i pezzi del puzzle.
    var platformCGImage: CGImage? {
        var rect = CGRect(origin: .zero, size: size)
        return cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }
}

extension Image {
    init(platformImage: PlatformImage) { self.init(nsImage: platformImage) }
}
#endif

/// Angoli delle schede: su tvOS quelli dello stile `.card`.
#if os(tvOS)
let cardRadius: CGFloat = 24
#else
let cardRadius: CGFloat = 16
#endif

/// Ruolo dei pulsanti che cancellano, fuori dagli elenchi e dagli avvisi: su tvOS `.destructive` li fa
/// rosso su rosso e non si leggono.
#if os(tvOS)
let deleteRole: ButtonRole? = nil
#else
let deleteRole: ButtonRole? = .destructive
#endif

extension View {
    /// Schede della home e dei giochi: su Apple TV lo stile `.card` del sistema (sollevamento e ombra
    /// con il fuoco); sul Mac una scheda che risponde al puntatore.
    @ViewBuilder
    func cardButtonStyle(macRadius: CGFloat = cardRadius) -> some View {
        #if os(tvOS)
        buttonStyle(.card)
        #else
        buttonStyle(HoverCardButtonStyle(radius: macRadius))
        #endif
    }

    /// Play/Pausa: il tasto del telecomando su Apple TV, la barra spaziatrice sul Mac.
    @ViewBuilder
    func onPlayPause(perform action: @escaping () -> Void) -> some View {
        #if os(tvOS)
        onPlayPauseCommand(perform: action)
        #else
        onKeyPress(.space) {
            action()
            return .handled
        }
        #endif
    }

    /// Campi di testo per nomi di rete e indirizzi: niente maiuscola automatica dove la tastiera la
    /// metterebbe (Apple TV); sul Mac non serve.
    @ViewBuilder
    func plainTextInput() -> some View {
        #if os(tvOS)
        textInputAutocapitalization(.never).autocorrectionDisabled()
        #else
        autocorrectionDisabled()
        #endif
    }

    /// Sul Mac le schermate a tutto schermo prendono subito il fuoco della tastiera, così frecce,
    /// spazio ed Esc funzionano senza cliccare prima. Su Apple TV il fuoco lo gestisce il sistema.
    @ViewBuilder
    func keyboardFocusOnMac() -> some View {
        #if os(macOS)
        modifier(KeyboardFocusOnAppear())
        #else
        self
        #endif
    }
}

#if os(macOS)
/// Scheda da premere: al passaggio del puntatore si solleva appena, premuta si abbassa.
private struct HoverCardButtonStyle: ButtonStyle {
    let radius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        HoverCard(configuration: configuration, radius: radius)
    }

    private struct HoverCard: View {
        let configuration: ButtonStyleConfiguration
        let radius: CGFloat
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovering = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            let pressed = configuration.isPressed && isEnabled
            let lifted = hovering && isEnabled && !pressed
            configuration.label
                .clipShape(shape)
                .overlay(shape.fill(Color.primary.opacity(pressed ? 0.12 : lifted ? 0.05 : 0)))
                .overlay(shape.strokeBorder(Color.primary.opacity(0.08)))
                .shadow(color: .black.opacity(lifted ? 0.2 : 0), radius: 10, y: 5)
                .scaleEffect(reduceMotion ? 1 : pressed ? 0.985 : lifted ? 1.015 : 1)
                .opacity(isEnabled ? 1 : 0.4)
                .animation(.easeOut(duration: 0.15), value: lifted)
                .animation(.easeOut(duration: 0.1), value: pressed)
                .contentShape(shape)
                .onHover { hovering = $0 }
        }
    }
}

private struct KeyboardFocusOnAppear: ViewModifier {
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onAppear { focused = true }
    }
}
#endif

extension View {
    /// Schermata da guardare, senza pulsanti: su tvOS qualcosa deve avere il fuoco, altrimenti il tasto
    /// Indietro del telecomando non torna alla schermata precedente.
    @ViewBuilder
    func passiveScreen() -> some View {
        #if os(tvOS)
        focusable()
        #else
        self
        #endif
    }

    /// Moduli delle impostazioni: sul Mac a schede con lo scorrimento, come in Impostazioni di Sistema (lo
    /// stile predefinito taglia le sezioni che non entrano nella finestra).
    @ViewBuilder
    func settingsForm() -> some View {
        #if os(macOS)
        formStyle(.grouped)
        #else
        self
        #endif
    }
}

/// Schermo sempre acceso: su Apple TV il blocco del timer di inattività, sul Mac un'attività che
/// impedisce lo spegnimento dello schermo.
@MainActor
enum KeepAwake {
    #if os(macOS)
    private static var activity: NSObjectProtocol?
    #endif

    static func set(_ keep: Bool) {
        #if os(tvOS)
        UIApplication.shared.isIdleTimerDisabled = keep
        #else
        if keep, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated], reason: "Slideshow")
        } else if !keep, let current = activity {
            ProcessInfo.processInfo.endActivity(current)
            activity = nil
        }
        #endif
    }
}

/// Risoluzione dello schermo in pixel (lato lungo, lato corto), per la misura delle foto degli invitati.
@MainActor
func screenPixelSize() -> CGSize? {
    #if os(tvOS)
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    return scene?.screen.nativeBounds.size
    #else
    guard let screen = NSScreen.main else { return nil }
    return CGSize(width: screen.frame.width * screen.backingScaleFactor, height: screen.frame.height * screen.backingScaleFactor)
    #endif
}
