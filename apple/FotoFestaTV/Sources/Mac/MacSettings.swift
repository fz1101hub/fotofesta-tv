#if os(macOS)
import AppKit
import SwiftUI

extension SettingsPane {
    var title: String {
        switch self {
        case .slideshow: L("settings.cat_slideshow")
        case .party: L("settings.cat_party")
        case .music: L("mac.music")
        case .venue: L("settings.cat_venue")
        case .devices: L("mac.devices")
        case .privacy: L("mac.privacy")
        }
    }

    var systemImage: String {
        switch self {
        case .slideshow: "play.rectangle"
        case .party: "party.popper"
        case .music: "music.note"
        case .venue: "building.2"
        case .devices: "lightbulb.led"
        case .privacy: "hand.raised"
        }
    }
}

/// Finestra Impostazioni (⌘,), una scheda per argomento. Con il chiosco acceso prima chiede il PIN, una
/// volta per apertura: la finestra non si richiude mentre la si usa.
struct MacSettings: View {
    @Environment(AppModel.self) private var model
    @State private var pane = MacSettings.firstPane
    @State private var asked = false
    @State private var unlocked = false

    var body: some View {
        Group {
            if unlocked {
                TabView(selection: $pane) {
                    ForEach(SettingsPane.allCases, id: \.self) { item in
                        page(item)
                            .tabItem { Label(item.title, systemImage: item.systemImage) }
                            .tag(item)
                    }
                }
            } else if asked {
                PinPadView(purpose: .settings) { pin in
                    unlocked = model.submitPin(pin, for: .settings)
                    return unlocked
                } onCancel: {
                    NSApp.keyWindow?.performClose(nil)
                }
            } else {
                Color.clear
            }
        }
        .frame(width: 680, height: 620)
        .modifier(MessageToast())
        .modifier(PinSheet { $0 == .set || $0 == .disable })
        .background(WindowEvents(onShow: ask, onClose: lock))
        .onAppear(perform: ask)
    }

    @ViewBuilder
    private func page(_ pane: SettingsPane) -> some View {
        if pane == .devices { DevicesView() } else { SettingsView(pane: pane) }
    }

    private func ask() {
        guard !asked else { return }
        asked = true
        unlocked = !model.kioskLocked
    }

    private func lock() {
        asked = false
        unlocked = false
    }

    /// Scheda aperta all'avvio; nelle schermate della CI la sceglie lo scenario ("settings_party").
    private static var firstPane: SettingsPane {
        #if DEBUG
        let scenario = ProcessInfo.processInfo.environment["FOTOFESTA_SCREENSHOT"] ?? ""
        if let pane = SettingsPane(rawValue: scenario.replacingOccurrences(of: "settings_", with: "")) { return pane }
        #endif
        return .slideshow
    }
}

/// Apertura e chiusura della finestra che contiene la vista: SwiftUI la tiene in memoria anche chiusa, e
/// `onAppear` non si ripete.
struct WindowEvents: NSViewRepresentable {
    var onShow: () -> Void = {}
    let onClose: () -> Void

    func makeNSView(context: Context) -> Holder { Holder() }

    func updateNSView(_ view: Holder, context: Context) {
        view.onShow = onShow
        view.onClose = onClose
    }

    final class Holder: NSView {
        var onShow: () -> Void = {}
        var onClose: () -> Void = {}

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let center = NotificationCenter.default
            center.removeObserver(self)
            guard let window else { return }
            center.addObserver(self, selector: #selector(shown), name: NSWindow.didBecomeKeyNotification, object: window)
            center.addObserver(self, selector: #selector(closed), name: NSWindow.willCloseNotification, object: window)
        }

        @objc private func shown() { onShow() }
        @objc private func closed() { onClose() }
    }
}
#endif
