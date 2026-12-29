import FotoFestaCore
import SwiftUI

extension TombolaCalls.Style {
    var title: String {
        switch self {
        case .tradition: L("tombola.style_tradition")
        case .smorfia: L("tombola.style_smorfia")
        case .bingo: L("tombola.style_bingo")
        case .digits: L("tombola.style_digits")
        case .number: L("tombola.style_number")
        }
    }
}

/// Come si chiamano i numeri della tombola: un modo per tutti e, numero per numero, la propria descrizione.
struct TombolaCallsView: View {
    private struct Edited: Identifiable { let id: Int }

    #if os(tvOS)
    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 28), count: 3)
    #else
    private static let columns = [GridItem(.adaptive(minimum: 220), spacing: 8)]
    #endif

    @Environment(AppModel.self) private var model
    @State private var editing: Edited?
    @State private var clearing = false

    var body: some View {
        let calls = model.guests.setup.tombola
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: tv(32, mac: 16)) {
                    ScreenTitle(title: L("tombola.calls_title"), subtitle: L("tombola.calls_body"))
                    styles(calls)
                    if calls.names.isEmpty {
                        Text(L("tombola.custom_phone")).font(.callout).foregroundStyle(Theme.secondaryText)
                    } else {
                        own(calls)
                    }
                    LazyVGrid(columns: Self.columns, spacing: tv(22, mac: 8)) {
                        ForEach(1...PartyTombola.numbers, id: \.self) { number in
                            Button { editing = Edited(id: number) } label: { row(number, own: calls.names[number] != nil) }
                                .cardButtonStyle()
                        }
                    }
                    .focusSection()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, tv(20, mac: 0))
            }
            .scrollClipDisabled()
        }
        .onAppear { model.guests.refreshWallAndSetup() }
        .sheet(item: $editing) { NumberEditor(number: $0.id) }
        .confirmationDialog(L("tombola.custom_clear"), isPresented: $clearing, titleVisibility: .visible) {
            Button(L("tombola.custom_clear"), role: .destructive) { model.clearTombolaNames() }
            Button(L("action.cancel"), role: .cancel) {}
        }
    }

    private func styles(_ calls: TombolaCalls.Settings) -> some View {
        let tradition = L("tombola.calls")
        let chosen = TombolaCalls.style(calls, tradition: tradition)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: tv(24, mac: 8)) {
                ForEach(TombolaCalls.styles(tradition), id: \.self) { style in
                    Button { model.setTombolaStyle(style) } label: { SwitchLabel(title: style.title, on: style == chosen) }
                        .tint(style == chosen ? Theme.highlight : nil)
                }
            }
        }
        .scrollClipDisabled()
        .focusSection()
    }

    private func own(_ calls: TombolaCalls.Settings) -> some View {
        HStack(spacing: tv(24, mac: 8)) {
            Button { model.setTombolaCustom(!calls.custom) } label: {
                SwitchLabel(title: L("tombola.custom_on", calls.names.count), systemImage: "pencil", on: calls.custom)
            }
            .tint(calls.custom ? Theme.highlight : nil)
            Button { clearing = true } label: { Label(L("tombola.custom_clear"), systemImage: "trash") }
        }
        .focusSection()
    }

    private func row(_ number: Int, own: Bool) -> some View {
        HStack(spacing: tv(18, mac: 8)) {
            Text("\(number)")
                .font(.system(size: tv(34, mac: 15), weight: .black, design: .rounded))
                .foregroundStyle(Theme.highlight)
                .frame(width: tv(56, mac: 26), alignment: .leading)
            Text(model.tombolaCall(number).name ?? "")
                .font(.callout)
                .foregroundStyle(Theme.text)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            if own { Image(systemName: "pencil").font(.callout).foregroundStyle(Theme.highlight) }
        }
        .lineLimit(1)
        .padding(.horizontal, tv(24, mac: 10))
        .frame(height: tv(78, mac: 34))
        .background(Theme.panel(own ? 0.2 : 0.12))
        .accessibilityElement(children: .combine)
    }
}

/// La descrizione di un numero: si scrive, si ascolta e si passa al numero dopo.
private struct NumberEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @FocusState private var writing: Bool
    @State private var text = ""
    @State var number: Int

    private var saved: String? { model.guests.setup.tombola.names[number] }

    /// Il numero come si chiamerebbe senza la descrizione.
    private var usual: TombolaCalls.Call {
        var calls = model.guests.setup.tombola
        calls.custom = false
        return TombolaCalls.call(number, settings: calls, tradition: L("tombola.calls"))
    }

    var body: some View {
        VStack(spacing: tv(32, mac: 14)) {
            Text("\(number)")
                .font(.system(size: tv(110, mac: 44), weight: .black, design: .rounded))
                .foregroundStyle(Theme.onHighlight)
                .frame(width: tv(220, mac: 88), height: tv(170, mac: 68))
                .background(Theme.highlight, in: RoundedRectangle(cornerRadius: tv(28, mac: 12), style: .continuous))
            if let name = usual.name { Text(L("tombola.custom_style", name)).font(.headline).foregroundStyle(Theme.secondaryText) }
            TextField(L("tombola.custom_field"), text: $text)
                .focused($writing)
                .frame(maxWidth: 900)
                #if os(macOS)
                .onSubmit { save() }
                #endif
            HStack(spacing: tv(24, mac: 8)) {
                Button(L("wifi.save")) { save() }
                if number < PartyTombola.numbers { Button(L("tombola.custom_next")) { saveAndNext() } }
                Button(L("tombola.custom_listen")) {
                    model.hearTombola(TombolaCalls.clean(text).map { TombolaCalls.Call(number: number, name: $0, voice: nil) } ?? usual)
                }
                if saved != nil {
                    Button(L("tombola.custom_remove"), role: .destructive) {
                        model.setTombolaName(number, nil)
                        dismiss()
                    }
                }
                Button(L("action.cancel"), role: .cancel) { dismiss() }
            }
        }
        .padding(tv(60, mac: 20))
        #if os(macOS)
        .frame(minWidth: 560)
        #endif
        .onAppear {
            text = saved ?? ""
            writing = true
        }
    }

    private func save() {
        model.setTombolaName(number, text)
        dismiss()
    }

    private func saveAndNext() {
        model.setTombolaName(number, text)
        number += 1
        text = saved ?? ""
        writing = true
    }
}
