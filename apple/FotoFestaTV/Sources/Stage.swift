import SwiftUI
#if os(macOS)
import Observation
#endif

// Misure delle schermate da guardare: slideshow, giochi in corso, tombola, spettacoli. Sono disegnate sui
// 1920×1080 punti della TV. Su Apple TV restano come sono; sul Mac seguono la grandezza della finestra, così
// in una finestra piccola ci stanno e a schermo intero si leggono da lontano. Le schermate di gestione del
// Mac non le usano: lì valgono i caratteri e le misure standard di macOS.

#if os(macOS)
/// Quanto è grande la parte della finestra dove si guarda, rispetto allo schermo della TV.
@Observable
final class Stage {
    static let shared = Stage()
    private(set) var scale: CGFloat = 0.55

    func fit(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let new = min(max(min(size.width / 1920, size.height / 1080), 0.3), 2)
        if abs(new - scale) > 0.005 { scale = new }
    }
}

/// Una misura della TV, in proporzione alla finestra.
func stage(_ value: CGFloat) -> CGFloat { value * Stage.shared.scale }

/// Un carattere di tvOS, in proporzione alla finestra.
func stageFont(_ style: Font.TextStyle) -> Font {
    let (size, weight): (CGFloat, Font.Weight) = switch style {
    case .largeTitle, .title: (76, .medium)
    case .title2: (57, .medium)
    case .title3: (48, .medium)
    case .headline: (38, .semibold)
    case .subheadline: (38, .regular)
    case .callout: (31, .medium)
    case .caption: (25, .medium)
    case .caption2, .footnote: (23, .medium)
    default: (29, .medium)
    }
    return .system(size: stage(size), weight: weight)
}

extension EnvironmentValues {
    /// Vero nelle schermate da guardare: il titolo sta anche nel contenuto, in grande.
    @Entry var onStage = false
}
#else
@inline(__always)
func stage(_ value: CGFloat) -> CGFloat { value }

func stageFont(_ style: Font.TextStyle) -> Font {
    switch style {
    case .largeTitle: .largeTitle
    case .title: .title
    case .title2: .title2
    case .title3: .title3
    case .headline: .headline
    case .subheadline: .subheadline
    case .callout: .callout
    case .caption: .caption
    case .caption2: .caption2
    case .footnote: .footnote
    default: .body
    }
}
#endif

/// Una misura diversa sulle due piattaforme, per le schermate di gestione: a distanza di divano sulla TV,
/// a distanza di scrivania sul Mac.
@inline(__always)
func tv(_ value: CGFloat, mac: CGFloat) -> CGFloat {
    #if os(tvOS)
    value
    #else
    mac
    #endif
}
