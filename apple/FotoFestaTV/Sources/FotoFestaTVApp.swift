import SwiftUI
#if os(macOS)
import AppKit
#endif

@main
struct FotoFestaTVApp: App {
    @State private var model = AppModel()
    #if os(macOS)
    @NSApplicationDelegateAdaptor private var delegate: MacAppDelegate
    #endif

    var body: some Scene {
        #if os(macOS)
        // Una sola finestra: due finestre avrebbero due feste e due server per gli invitati.
        Window("FotoFesta TV", id: "main") {
            RootView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 600)
                // Con Impostazioni aperte la chiusura della finestra non basterebbe a uscire dall'app.
                .background(WindowEvents(onClose: { DispatchQueue.main.async { NSApp.terminate(nil) } }))
        }
        .defaultSize(width: 1280, height: 820)
        .commands { MacCommands(model: model) }

        Settings {
            MacSettings().environment(model)
        }
        #else
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
        }
        #endif
    }
}

#if os(macOS)
/// Chiusa la finestra l'app termina: la festa e il server per gli invitati non restano attivi di nascosto.
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    #if DEBUG
    /// Aspetto chiaro o scuro per le schermate della CI (scripts/mac_screenshots.sh).
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let name = ProcessInfo.processInfo.environment["FOTOFESTA_APPEARANCE"] else { return }
        NSApp.appearance = NSAppearance(named: name == "Dark" ? .darkAqua : .aqua)
        // In primo piano, come la vede chi la usa: senza, pulsanti e titoli sono spenti.
        NSApp.activate(ignoringOtherApps: true)
    }
    #endif
}
#endif
