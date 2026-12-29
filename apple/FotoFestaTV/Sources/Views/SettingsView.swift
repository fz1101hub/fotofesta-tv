import FotoFestaCore
import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
/// Schede della finestra Impostazioni del Mac.
enum SettingsPane: String, CaseIterable {
    case slideshow, party, music, venue, devices, privacy
}
#endif

/// Impostazioni. Su Apple TV come nell'app Impostazioni di tvOS: a sinistra l'icona dell'app (AppLogo, una
/// copia piatta dell'icona a livelli), a destra un elenco nativo diviso in sezioni. Sul Mac una scheda per
/// argomento nella finestra Impostazioni (MacSettings).
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    #if os(tvOS)
    @FocusState private var policyFocused: Bool
    #endif
    /// Impostazioni all'apertura della schermata.
    @State private var opened: SlideshowSettings?
    @State private var openedParty: Set<String> = []
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    let pane: SettingsPane
    @State private var exporting = false
    @State private var exportDocument = ConfigDocument(data: Data())
    @State private var importing = false
    #endif

    var body: some View {
        content
            .onAppear {
                guard opened == nil else { return }
                opened = model.settings
                openedParty = partyChanges
            }
    }

    #if os(macOS)
    private var content: some View {
        Form {
            switch pane {
            case .slideshow:
                Section { playbackRows }
                Section { effectRows }
                Section { timeRows }
                showAllSection
            case .party:
                Section {
                    partyRows
                } footer: {
                    Text(L("guests.approval_body"))
                }
                Section { phoneRows }
                Section { keepingRows }
                Section { wifiRows }
                showAllSection
            case .music: MusicSection()
            case .venue:
                Section { startRows }
                Section { screenRows }
                Section { fixedRows }
                if advanced(changed: false) { Section { configRows } }
                showAllSection
            case .devices: EmptyView()
            case .privacy: privacySections
            }
        }
        .formStyle(.grouped)
        .fileExporter(isPresented: $exporting, document: exportDocument, contentType: .json, defaultFilename: VenueConfig.fileName) { result in
            if case .failure = result { model.showMessage(L("message.export_failed")) } else { model.showMessage(L("message.export_done")) }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard case let .success(url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url) { _ = model.importConfig(data) } else { model.showMessage(L("message.import_failed")) }
        }
    }

    /// Configurazione da passare a un altro schermo.
    @ViewBuilder
    private var configRows: some View {
        LabeledContent {
            Button(L("mac.export")) {
                exportDocument = ConfigDocument(data: model.exportConfig() ?? Data())
                exporting = true
            }
        } label: {
            described(L("settings.export"), L("settings.export_body"))
        }
        LabeledContent {
            Button(L("mac.import")) { importing = true }
        } label: {
            described(L("settings.import"), L("settings.import_body"))
        }
    }

    /// Una schermata della finestra principale, che passa davanti.
    private func show(_ path: [Route]) {
        model.path = path
        openWindow(id: "main")
    }
    #else
    private var content: some View {
        HStack(spacing: 0) {
            VStack(spacing: 32) {
                Image("AppLogo")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 600)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
                Text("FotoFesta TV").font(.title2.bold())
                Text(L("settings.subtitle_local"))
                    .font(.callout)
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)

            form
                .settingsForm()
                .frame(maxWidth: .infinity)
        }
        .navigationTitle(L("settings.title"))
    }

    private var form: some View {
        Form {
            Section(L("settings.cat_slideshow")) {
                playbackRows
                effectRows
                timeRows
            }

            Section {
                partyRows
                phoneRows
                keepingRows
                wifiRows
            } header: {
                Text(L("settings.cat_party"))
            } footer: {
                Text(L("guests.approval_body"))
            }

            Section(L("settings.cat_venue")) {
                startRows
                screenRows
                fixedRows
            }
            showAllSection
            privacySections
        }
    }
    #endif

    // MARK: - Slideshow

    /// Come scorrono le foto.
    @ViewBuilder
    private var playbackRows: some View {
        let settings = model.settings
        Picker(L("settings.interval"), selection: binding(\.intervalSeconds)) {
            ForEach(intervalOptions(including: settings.intervalSeconds), id: \.self) { seconds in
                Text(LP("settings.interval_value", seconds)).tag(seconds)
            }
        }
        Picker(L("settings.transition"), selection: binding(\.transition)) {
            Text(L("transition.fade")).tag(TransitionStyle.fade)
            Text(L("transition.slide")).tag(TransitionStyle.slide)
            Text(L("transition.zoom")).tag(TransitionStyle.zoom)
            Text(L("transition.zapping")).tag(TransitionStyle.zapping)
        }
        Picker(selection: binding(\.fitMode)) {
            Text(L("fit.blur")).tag(FitMode.blur)
            Text(L("fit.contain")).tag(FitMode.contain)
            Text(L("fit.crop")).tag(FitMode.crop)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("settings.fit"))
                Text(fitDescription(settings.fitMode)).font(.caption).foregroundStyle(.secondary)
            }
        }
        Picker(selection: binding(\.layout)) {
            Text(L("layout.single")).tag(SlideshowLayout.single)
            Text(L("layout.mosaic")).tag(SlideshowLayout.mosaic)
            Text(L("layout.stack")).tag(SlideshowLayout.stack)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("settings.layout"))
                Text(settings.layout == .mosaic ? L("layout.mosaic_body") : settings.layout == .stack ? L("layout.stack_body") : L("layout.single_body"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        Toggle(L("settings.shuffle"), isOn: binding(\.shuffle))
        Toggle(isOn: binding(\.videos)) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("settings.videos"))
                Text(L("settings.videos_body")).font(.caption).foregroundStyle(.secondary)
            }
        }
        if settings.videos {
            Toggle(isOn: binding(\.videoSound)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.video_sound"))
                    Text(L("settings.video_sound_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    /// Che cosa si vede sopra e intorno alle foto.
    @ViewBuilder
    private var effectRows: some View {
        let settings = model.settings
        // Con "Riduci movimento" (dell'app o di sistema) il movimento lento resta spento.
        if advanced(\.kenBurns) {
            Toggle(L("settings.ken_burns"), isOn: binding(\.kenBurns))
                .disabled(settings.reducedMotion || systemReduceMotion)
        }
        Toggle(L("settings.reduced_motion"), isOn: binding(\.reducedMotion))
        Toggle(L("settings.clock"), isOn: binding(\.showClock))
        if advanced(\.filter) {
            Picker(L("settings.filter"), selection: binding(\.filter)) {
                ForEach(PhotoFilter.allCases, id: \.self) { filter in
                    Text(filterName(filter)).tag(filter)
                }
            }
        }
        if advanced(\.panoramas) {
            Toggle(isOn: binding(\.panoramas)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.panoramas"))
                    Text(L("settings.panoramas_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        if advanced(\.rivalParty) {
            Toggle(isOn: binding(\.rivalParty)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.rival_party"))
                    Text(L("settings.rival_party_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        if advanced(\.boredScreen) {
            Toggle(isOn: binding(\.boredScreen)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.bored"))
                    Text(L("settings.bored_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        if advanced(\.confetti) {
            Toggle(isOn: binding(\.confetti)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.confetti"))
                    Text(L("settings.confetti_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        if advanced(\.newsMode) {
            Toggle(isOn: binding(\.newsMode)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.news"))
                    Text(L("settings.news_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        if advanced(\.openingTitles) {
            Toggle(isOn: binding(\.openingTitles)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.opening"))
                    Text(L("settings.opening_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        if advanced(\.portrait) {
            Toggle(isOn: binding(\.portrait)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.portrait"))
                    Text(L("settings.portrait_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    /// Pausa automatica e conto alla rovescia.
    @ViewBuilder
    private var timeRows: some View {
        let settings = model.settings
        Picker(L("settings.sleep_timer"), selection: binding(\.sleepTimerMinutes)) {
            Text(L("settings.off")).tag(0)
            ForEach(sleepOptions(including: settings.sleepTimerMinutes), id: \.self) { minutes in
                Text(L("settings.minutes", minutes)).tag(minutes)
            }
        }
        Toggle(isOn: binding(\.countdown)) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("settings.countdown"))
                Text(L("settings.countdown_body")).font(.caption).foregroundStyle(.secondary)
            }
        }
        if settings.countdown {
            Picker(L("settings.countdown_time"), selection: binding(\.countdownMinutes)) {
                ForEach(Countdown.timeOptions, id: \.self) { minutes in
                    Text(timeLabel(minutes)).tag(minutes)
                }
            }
            Picker(L("settings.countdown_event"), selection: binding(\.countdownEvent)) {
                ForEach(CountdownEvent.allCases, id: \.self) { event in
                    Text(countdownName(event)).tag(event)
                }
            }
        }
    }

    // MARK: - Festa

    @ViewBuilder
    private var partyRows: some View {
        let settings = model.settings
        let guests = model.guests
        Picker(selection: Binding(get: { settings.template }, set: { template in model.applyTemplate(template) })) {
            ForEach(PartyTemplate.allCases, id: \.self) { template in
                Text(templateName(template)).tag(template)
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("settings.template"))
                Text(L("settings.template_body")).font(.caption).foregroundStyle(.secondary)
            }
        }
        Toggle(L("guests.qr_in_slideshow"), isOn: Binding(get: { guests.qrInSlideshow }, set: { guests.setQRInSlideshow($0) }))
        Toggle(L("guests.approval"), isOn: Binding(get: { guests.approval }, set: { guests.setApproval($0) }))
    }

    /// Che cosa si può fare dai telefoni.
    @ViewBuilder
    private var phoneRows: some View {
        let guests = model.guests
        if advancedParty("reactions") {
            Toggle(isOn: Binding(get: { guests.reactionsEnabled }, set: { guests.setReactionsEnabled($0) })) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.phone_reactions"))
                    Text(L("settings.phone_reactions_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        Toggle(isOn: Binding(get: { guests.hostEnabled }, set: { guests.setHostEnabled($0) })) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("settings.phone_host"))
                Text(L("settings.phone_host_body")).font(.caption).foregroundStyle(.secondary)
            }
        }
        if advancedParty("messages") {
            Toggle(isOn: Binding(get: { guests.messagesEnabled }, set: { guests.setMessagesEnabled($0) })) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.phone_messages"))
                    Text(L("settings.phone_messages_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        if advancedParty("songs") {
            Toggle(isOn: Binding(get: { guests.songsEnabled }, set: { guests.setSongsEnabled($0) })) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.song_requests"))
                    Text(L("settings.song_requests_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        Toggle(isOn: Binding(get: { guests.albumEnabled }, set: { guests.setAlbumEnabled($0) })) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("settings.guest_album"))
                Text(L("settings.guest_album_body")).font(.caption).foregroundStyle(.secondary)
            }
        }
        if advancedParty("videos") {
            Toggle(isOn: Binding(get: { guests.videosEnabled }, set: { guests.setVideosEnabled($0) })) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.guest_videos"))
                    Text(L("settings.guest_videos_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        if advancedParty("limit") {
            Picker(selection: Binding(get: { guests.photoLimit }, set: { guests.setPhotoLimit($0) })) {
                ForEach(PhotoLimit.allCases, id: \.self) { limit in
                    Text(limit.label).tag(limit)
                }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.photo_limit"))
                    Text(L("settings.photo_limit_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        if advancedParty("best") {
            Toggle(isOn: Binding(get: { guests.bestPhotos }, set: { guests.setBestPhotos($0) })) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.best_photos"))
                    Text(L("settings.best_photos_body")).font(.caption).foregroundStyle(.secondary)
                    if !guests.skippedPhotos.isEmpty {
                        Text(LP("settings.best_photos_skipped", guests.skippedPhotos.count)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        if advancedParty("aging") {
            Toggle(isOn: Binding(get: { guests.agingPhotos }, set: { guests.setAgingPhotos($0) })) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.aging"))
                    Text(L("settings.aging_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    /// Che cosa resta della festa sul dispositivo.
    @ViewBuilder
    private var keepingRows: some View {
        let guests = model.guests
        Toggle(isOn: Binding(get: { guests.noTraces }, set: { guests.setNoTraces($0) })) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("settings.no_traces"))
                Text(L("settings.no_traces_body")).font(.caption).foregroundStyle(.secondary)
            }
        }
        if advancedParty("history") {
            Toggle(isOn: Binding(get: { guests.keepHistory }, set: { guests.setKeepHistory($0) })) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.history"))
                    Text(L("settings.history_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        if guests.keepHistory || !guests.pastParties.isEmpty {
            Button(L("settings.history_open", guests.pastParties.count)) {
                #if os(macOS)
                show([.history])
                #else
                model.path.append(.history)
                #endif
            }
        }
        if advancedParty("resume") {
            Toggle(isOn: Binding(get: { guests.resumeParty }, set: { guests.setResumeParty($0) })) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.resume"))
                    Text(L("settings.resume_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        #if os(macOS)
        if advancedParty("backup") {
            Toggle(isOn: Binding(get: { guests.backupCopy }, set: { guests.setBackupCopy($0) })) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("settings.backup"))
                    Text(L("settings.backup_body")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        #endif
    }

    @ViewBuilder
    private var wifiRows: some View {
        let guests = model.guests
        #if os(macOS)
        LabeledContent(L("guests.wifi")) {
            HStack {
                Text(guests.wifi?.ssid ?? L("settings.wifi_none"))
                Button(L("mac.change")) { show([.guests, .guestWifi]) }
            }
        }
        #else
        NavigationLink(value: Route.guestWifi) {
            LabeledContent(L("guests.wifi"), value: guests.wifi?.ssid ?? L("settings.wifi_none"))
        }
        #endif
        if guests.wifi != nil {
            Button(L("settings.wifi_remove_item")) { guests.saveWifi(nil) }
        }
    }

    // MARK: - Essenziale, account e privacy

    @ViewBuilder
    private var showAllSection: some View {
        if model.settings.essential {
            Section {
                #if os(macOS)
                LabeledContent {
                    Button(L("hub.show_all")) { model.updateSettings { $0.essential = false } }
                } label: {
                    described(L("settings.show_all"), L("settings.show_all_body"))
                }
                #else
                Button { model.updateSettings { $0.essential = false } } label: {
                    described(L("settings.show_all"), L("settings.show_all_body"))
                }
                #endif
            }
        }
    }

    @ViewBuilder
    private var privacySections: some View {
        Section {
            Button(L("settings.google_disconnect"), role: .destructive) {
                model.disconnectGoogle()
            }
        } header: {
            Text(L("settings.cat_privacy"))
        } footer: {
            Text(L("settings.privacy"))
        }

        if let url = model.privacyPolicyURL {
            #if os(macOS)
            Section {
                if let link = URL(string: url) { Link(L("settings.privacy_policy"), destination: link) }
            }
            #else
            Section(L("settings.privacy_policy")) {
                // Su tvOS non si aprono link: l'informativa si legge sul telefono. La riga è
                // focalizzabile perché l'elenco scorra fin qui con il telecomando.
                HStack(spacing: 40) {
                    QRCodeView(text: url, accessibilityLabel: L("settings.privacy_policy"), size: 240)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    VStack(alignment: .leading, spacing: 12) {
                        Text(L("settings.privacy_policy_hint"))
                        Text(url).font(.callout).foregroundStyle(.secondary)
                    }
                }
                .padding(16)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(policyFocused ? Color.white : .clear, lineWidth: 4))
                .focusable()
                .focused($policyFocused)
            }
            #endif
        }
    }

    // MARK: - Evento e uso fisso in un locale

    /// Modalità Essenziale, guida e, su Apple TV, dispositivi della festa (sul Mac hanno una scheda).
    @ViewBuilder
    private var startRows: some View {
        Toggle(isOn: binding(\.essential)) {
            described(L("settings.essential"), L("settings.essential_body"))
        }
        #if os(macOS)
        LabeledContent {
            Button(L("mac.open")) {
                model.startGuide()
                openWindow(id: "main")
            }
        } label: {
            described(L("settings.guide"), L("settings.guide_body"))
        }
        #else
        Button { model.startGuide() } label: {
            described(L("settings.guide"), L("settings.guide_body"))
        }
        #endif
        #if os(tvOS)
        if advanced(changed: false) {
            NavigationLink(value: Route.devices) {
                described(L("devices.title"), L("settings.devices_body"))
            }
        }
        #endif
    }

    /// Qualità delle foto, cornice, sponsor, margini e annunci letti ad alta voce.
    @ViewBuilder
    private var screenRows: some View {
        let settings = model.settings
        if advanced(\.livePhotos) {
            Toggle(isOn: binding(\.livePhotos)) {
                described(L("settings.live_photos"), L("settings.live_photos_body"))
            }
        }
        if advanced(\.hdrPhotos) {
            Toggle(isOn: binding(\.hdrPhotos)) {
                described(L("settings.hdr"), L("settings.hdr_body"))
            }
        }
        if advanced(\.frameStyle) {
            Picker(selection: binding(\.frameStyle)) {
                Text(L("settings.frame_none")).tag(FrameStyle.none)
                Text(L("settings.frame_band")).tag(FrameStyle.band)
                Text(L("settings.frame_border")).tag(FrameStyle.border)
                Text(L("settings.frame_theme")).tag(FrameStyle.theme)
            } label: {
                described(L("settings.frame"), L("settings.frame_body"))
            }
        }
        if advanced(\.sponsorEvery) {
            Picker(selection: binding(\.sponsorEvery)) {
                ForEach(SlideshowSettings.sponsorOptions, id: \.self) { every in
                    Text(every == 0 ? L("settings.off") : LP("settings.sponsors_every", every)).tag(every)
                }
            } label: {
                described(L("settings.sponsors"), L("settings.sponsors_body"))
            }
        }
        if advanced(\.screenMargin) {
            Picker(selection: binding(\.screenMargin)) {
                ForEach(SlideshowSettings.marginOptions, id: \.self) { margin in
                    Text(margin == 0 ? L("settings.off") : "\(margin)%").tag(margin)
                }
            } label: {
                described(L("settings.margin"), L("settings.margin_body"))
            }
        }
        if advanced(\.speakAnnouncements) {
            Toggle(isOn: binding(\.speakAnnouncements)) {
                described(L("settings.speak"), L("settings.speak_body"))
            }
        }
    }

    /// Chiosco, festa sempre attiva e azzeramento notturno.
    @ViewBuilder
    private var fixedRows: some View {
        let settings = model.settings
        if advanced(\.kiosk) {
            Toggle(isOn: Binding(get: { settings.kiosk && model.kioskLock.hasPin }, set: { _ in model.toggleKiosk() })) {
                described(L("settings.kiosk"), L("settings.kiosk_body"))
            }
        }
        if advanced(\.alwaysParty) {
            Toggle(isOn: binding(\.alwaysParty)) {
                described(L("settings.always_party"), L("settings.always_party_body"))
            }
        }
        if advanced(\.nightlyReset) {
            Picker(selection: binding(\.nightlyReset)) {
                ForEach(SlideshowSettings.resetOptions, id: \.self) { hour in
                    Text(hour < 0 ? L("settings.off") : String(format: "%02d:00", hour)).tag(hour)
                }
            } label: {
                described(L("settings.nightly_reset"), L("settings.nightly_reset_body"))
            }
        }
    }

    /// Con la modalità Essenziale le opzioni avanzate restano nascoste, salvo quelle già modificate:
    /// niente resta acceso di nascosto. Una voce riportata al valore iniziale non sparisce finché la
    /// schermata è aperta.
    private func advanced<Value: Equatable>(_ keyPath: KeyPath<SlideshowSettings, Value>) -> Bool {
        let initial = SlideshowSettings()[keyPath: keyPath]
        return advanced(changed: model.settings[keyPath: keyPath] != initial || opened.map { $0[keyPath: keyPath] != initial } ?? false)
    }

    private func advanced(changed: Bool) -> Bool { !model.settings.essential || changed }

    /// Come sopra, per le opzioni della festa, che stanno in `GuestParty`.
    private func advancedParty(_ key: String) -> Bool { advanced(changed: partyChanges.contains(key) || openedParty.contains(key)) }

    private var partyChanges: Set<String> {
        let guests = model.guests
        var changes: Set<String> = []
        if !guests.reactionsEnabled { changes.insert("reactions") }
        if !guests.messagesEnabled { changes.insert("messages") }
        if !guests.songsEnabled { changes.insert("songs") }
        if !guests.videosEnabled { changes.insert("videos") }
        if !guests.bestPhotos { changes.insert("best") }
        if guests.agingPhotos { changes.insert("aging") }
        if guests.keepHistory { changes.insert("history") }
        if !guests.resumeParty { changes.insert("resume") }
        if guests.backupCopy { changes.insert("backup") }
        if guests.photoLimit != .unlimited { changes.insert("limit") }
        return changes
    }

    private func described(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            Text(body).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<SlideshowSettings, Value>) -> Binding<Value> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { newValue in model.updateSettings { $0[keyPath: keyPath] = newValue } }
        )
    }

    private func filterName(_ filter: PhotoFilter) -> String {
        switch filter {
        case .none: L("filter.none")
        case .blackWhite: L("filter.bw")
        case .sepia: L("filter.sepia")
        case .warm: L("filter.warm")
        case .cool: L("filter.cool")
        case .vintage: L("filter.vintage")
        }
    }

    private func templateName(_ template: PartyTemplate) -> String {
        switch template {
        case .none: L("template.none")
        case .birthday: L("template.birthday")
        case .wedding: L("template.wedding")
        case .newYear: L("template.new_year")
        case .graduation: L("template.graduation")
        case .kids: L("template.kids")
        case .reunion: L("template.reunion")
        case .christmas: L("template.christmas")
        case .halloween: L("template.halloween")
        }
    }

    private func fitDescription(_ mode: FitMode) -> String {
        switch mode {
        case .blur: return L("fit.blur_body")
        case .contain: return L("fit.contain_body")
        case .crop: return L("fit.crop_body")
        }
    }

    /// Orario del conto alla rovescia nel formato del dispositivo (21:30 o 9:30 PM).
    private func timeLabel(_ minutesOfDay: Int) -> String {
        var components = DateComponents()
        components.hour = minutesOfDay / 60
        components.minute = minutesOfDay % 60
        guard let date = Calendar.current.date(from: components) else { return "" }
        return date.formatted(date: .omitted, time: .shortened)
    }

    /// Include anche un valore impostato altrove (es. da una versione precedente) per non perderlo.
    private func intervalOptions(including value: Int) -> [Int] {
        Array(Set(SlideshowSettings.intervalOptions + [value])).sorted()
    }

    private func sleepOptions(including value: Int) -> [Int] {
        Array(Set(SlideshowSettings.sleepTimerOptions + (value > 0 ? [value] : []))).sorted()
    }
}
