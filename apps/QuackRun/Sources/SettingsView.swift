import AuthenticationServices
import SwiftUI
import QuackCore

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(CloudBackupService.self) private var cloud
    @State private var name = ""
    @State private var showRestore = false

    var body: some View {
        NavigationStack {
            Form {
                creatureSection
                dataSection
                weatherSection
                milestonesSection
                Section {
                    Toggle("Avvisami quando ha fame", isOn: Binding(
                        get: { model.data.settings.notifications },
                        set: { v in
                            model.mutate { $0.settings.notifications = v }
                            if v { Task { _ = await HungerNotifier.requestAuthorization() } }
                        }))
                } header: { Text("Notifiche") } footer: {
                    Text("Una notifica locale quando la creatura diventa affamata e quando diventa triste (mai di notte).")
                }
                backupSection
                Section("Info") {
                    LabeledContent("Versione", value: "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""))")
                    if !SharedStore.isShared {
                        Text("App Group non disponibile: il widget non vede i dati.").font(.footnote).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Impostazioni")
            .sheet(isPresented: $showRestore) { CloudRestoreView(firstLaunch: false) }
            .onAppear { name = model.activeState?.petName ?? "" }
        }
    }

    // MARK: Creature

    private var creatureSection: some View {
        let unlocked = PetEngine.unlockedSpecies(data: model.data, now: Date())
        let sp = model.species
        let st = model.activeState
        return Section {
            Picker("Creatura attiva", selection: Binding(get: { model.data.activeSpeciesID }, set: { model.setActiveSpecies($0) })) {
                ForEach(unlocked) { Text($0.name).tag($0.id) }
            }
            TextField("Nome (\(sp.defaultPetName))", text: $name)
                .submitLabel(.done)
                .onSubmit { model.rename(name) }
            Toggle("Livello automatico", isOn: Binding(
                get: { st?.manualLevel == nil },
                set: { auto in model.setManualLevel(auto ? nil : PetEngine.level(species: sp, state: st ?? SpeciesState(speciesID: sp.id, adoptedAt: Date()))) }))
            if let manual = st?.manualLevel {
                Picker("Livello", selection: Binding(get: { manual }, set: { model.setManualLevel($0) })) {
                    ForEach(Array(sp.levels.enumerated()), id: \.offset) { i, l in Text(l.name).tag(i) }
                }
            }
        } header: { Text("Creatura") } footer: {
            Text("Ogni creatura ha il suo stato (km, livello, ultimo pasto). In automatico il livello segue i km e non scende mai.")
        }
    }

    // MARK: Data source

    private var dataSection: some View {
        Section {
            Picker("Sorgente", selection: Binding(get: { model.data.settings.source }, set: { model.setSource($0) })) {
                ForEach(DataSource.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            NavigationLink {
                StravaSettingsView()
            } label: {
                LabeledContent("Strava", value: model.data.strava.connected ? "Collegato" : "Non collegato")
            }
            if model.data.settings.source == .health {
                if model.data.health.authorized {
                    Button("Sincronizza da Salute") { Task { await model.syncHealth() } }
                    if let d = model.data.health.lastSync {
                        LabeledContent("Ultima lettura", value: "\(QuackFormat.dayMonth(d)), \(QuackFormat.time(d))")
                    }
                } else {
                    Button("Autorizza Salute") { Task { await model.connectHealth() } }
                }
                if let e = model.data.health.lastError { Text(e).font(.footnote).foregroundStyle(.red) }
            }
        } header: { Text("Allenamenti") } footer: {
            Text("Strava è la sorgente principale; Salute è il ripiego se Strava non va. Contano solo gli allenamenti della sorgente scelta.")
        }
    }

    // MARK: Weather

    private var weatherSection: some View {
        Section {
            if let place = model.data.settings.weatherPlace ?? (model.data.settings.weatherLat != nil ? "Posizione scelta" : nil) {
                LabeledContent("Posizione", value: place)
            } else {
                LabeledContent("Posizione", value: model.weatherCoordinate == nil ? "Nessuna" : "Ultimo allenamento")
            }
            Button("Usa la mia posizione") { Task { await model.useCurrentLocationForWeather() } }
            if model.data.settings.weatherLat != nil {
                Button("Usa il luogo dell'ultimo allenamento") { Task { await model.useLatestActivityForWeather() } }
            }
            if let w = model.data.weather?.at(Date()) {
                LabeledContent("Adesso") {
                    Label("\(Int(w.temperature.rounded()))°", systemImage: w.symbol).symbolRenderingMode(.multicolor)
                }
            }
        } header: { Text("Meteo") } footer: {
            Text("Il meteo (Open-Meteo) decide gli accessori: impermeabile, occhiali da sole, sciarpa.")
        }
    }

    // MARK: Milestones

    private var milestonesSection: some View {
        Section {
            ForEach(model.data.settings.milestones) { m in
                NavigationLink { MilestoneEditor(milestone: m) } label: {
                    LabeledContent(m.name, value: QuackFormat.dayMonthYear(m.date))
                }
            }
            Button("Aggiungi traguardo") {
                let m = Milestone(id: UUID().uuidString, name: "Nuova gara", date: Date().addingTimeInterval(60 * 86_400))
                model.mutate { $0.settings.milestones.append(m) }
            }
        } header: { Text("Traguardi") } footer: {
            Text("Countdown nella scheda Allenamenti. Dopo la maratona di Copenhagen la paperella indossa la medaglia.")
        }
    }

    // MARK: Backup

    private var backupSection: some View {
        Section {
            Toggle("Backup automatico", isOn: Binding(get: { model.data.settings.cloudBackup },
                                                     set: { v in model.mutate { $0.settings.cloudBackup = v } }))
            Button {
                Task {
                    if await cloud.backup(force: true) { model.show("Backup salvato su iCloud") }
                }
            } label: {
                HStack {
                    Text("Esegui backup ora")
                    if cloud.isWorking { Spacer(); ProgressView() }
                }
            }
            .disabled(cloud.isWorking)
            Button("Ripristina da iCloud") { showRestore = true }
            if let d = cloud.lastBackupAt {
                LabeledContent("Ultimo backup", value: "\(QuackFormat.dayMonth(d)), \(QuackFormat.time(d))")
            }
            if let e = cloud.lastError { Text(e).font(.footnote).foregroundStyle(.red) }
        } header: { Text("Backup iCloud") } footer: {
            Text("In File › iCloud Drive › Backup › QuackRun, con lo stato di ogni creatura. Le credenziali Strava non vengono salvate.")
        }
    }
}

struct MilestoneEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var milestone: Milestone
    @State private var km = ""

    var body: some View {
        Form {
            TextField("Nome", text: $milestone.name)
            DatePicker("Data e ora", selection: $milestone.date)
            TextField("Distanza (km)", text: $km).keyboardType(.decimalPad)
            if milestone.id == Milestone.copenhagenID {
                Button("Ripristina data ufficiale (9 maggio 2027)") { milestone.date = Milestone.copenhagen.date }
            } else {
                Button("Elimina traguardo", role: .destructive) {
                    let id = milestone.id
                    model.mutate { $0.settings.milestones.removeAll { $0.id == id } }
                    dismiss()
                }
            }
        }
        .navigationTitle(milestone.name)
        .onAppear { km = milestone.distanceKm.map { String($0) } ?? "" }
        .onDisappear(perform: save)
    }

    private func save() {
        var m = milestone
        m.distanceKm = Double(km.replacingOccurrences(of: ",", with: "."))
        model.mutate { d in
            if let i = d.settings.milestones.firstIndex(where: { $0.id == m.id }) { d.settings.milestones[i] = m }
        }
    }
}

/// Strava: credentials (Keychain, or from the build), connection, sync.
struct StravaSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.webAuthenticationSession) private var webAuth
    @State private var clientID = Keychain.string("strava.clientID") ?? ""
    @State private var secret = Keychain.string("strava.clientSecret") ?? ""
    @State private var connecting = false
    @State private var confirmReread = false

    var body: some View {
        let s = model.data.strava
        Form {
            Section {
                LabeledContent("Stato", value: s.connected ? "Collegato\(model.stravaAthlete.map { " come \($0)" } ?? "")" : "Non collegato")
                if let d = s.lastSync {
                    LabeledContent("Ultima sincronizzazione", value: "\(QuackFormat.dayMonth(d)), \(QuackFormat.time(d))")
                }
                LabeledContent("Allenamenti letti", value: "\(model.data.activities.filter { $0.source == .strava }.count)")
                if let e = s.lastError { Text(e).font(.footnote).foregroundStyle(.red) }
                if model.syncing, let p = model.syncProgress { HStack { ProgressView(); Text(p).foregroundStyle(.secondary) } }
                if s.connected {
                    Button("Sincronizza ora") { Task { await model.syncStrava() } }.disabled(model.syncing)
                    Button("Rileggi tutto lo storico") { confirmReread = true }.disabled(model.syncing)
                    Button("Scollega Strava", role: .destructive) { model.disconnectStrava() }
                } else {
                    Button {
                        Task { await connect() }
                    } label: {
                        HStack {
                            Text("Collega Strava").bold()
                            if connecting { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(!model.stravaConfigured || connecting)
                }
            } header: { Text("Account") } footer: {
                Text("La prima volta legge tutto lo storico e la creatura parte dal livello giusto; poi solo i nuovi allenamenti, anche in background.")
            }

            Section {
                TextField("Client ID", text: $clientID).keyboardType(.numberPad)
                SecureField("Client Secret", text: $secret)
                Button("Salva credenziali") {
                    Keychain.setString(clientID.nonEmpty, for: "strava.clientID")
                    Keychain.setString(secret.nonEmpty, for: "strava.clientSecret")
                    model.show("Credenziali salvate")
                }
                .disabled(clientID.nonEmpty == nil || secret.nonEmpty == nil)
                if StravaCredentials.fromBuild {
                    Label("Credenziali presenti anche nella build", systemImage: "checkmark.seal").font(.footnote).foregroundStyle(.secondary)
                }
            } header: { Text("Credenziali API") } footer: {
                Text("Da strava.com/settings/api (Authorization Callback Domain: localhost). Restano nel portachiavi del telefono, mai nel backup; hanno la precedenza su quelle della build.")
            }
        }
        .navigationTitle("Strava")
        .confirmationDialog("Rileggere tutto lo storico?", isPresented: $confirmReread, titleVisibility: .visible) {
            Button("Rileggi") { Task { await model.rereadStravaHistory() } }
        } message: { Text("Utile se hai modificato o cancellato attività su Strava. Il livello raggiunto non scende.") }
    }

    private func connect() async {
        connecting = true
        defer { connecting = false }
        let config = StravaCredentials.config
        do {
            let callback = try await webAuth.authenticate(using: config.authorizeURL, callbackURLScheme: "quackrun",
                                                          preferredBrowserSession: .shared)
            guard let code = StravaConfig.code(fromCallback: callback) else {
                model.errorMessage = "Autorizzazione Strava non completata."
                return
            }
            await model.connectStrava(code: code)
        } catch {
            if (error as? ASWebAuthenticationSessionError)?.code != .canceledLogin {
                model.errorMessage = "Collegamento non riuscito: \(error.localizedDescription)"
            }
        }
    }
}
