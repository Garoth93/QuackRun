# CLAUDE.md — regole di lavoro per questa repo

App iOS **nativa (Swift + SwiftUI)** QuackRun: un tamagotchi di creature che
vivono degli allenamenti. Il codice viene scritto su Linux (Claude Code) e
compilato **solo** su GitHub Actions con runner macOS. Non va su App Store:
l'app arriva sull'iPhone con **TestFlight** (firma automatica in CI,
`testflight.yml`); il `.ipa` non firmato di `build-ipa.yml` resta come ripiego.

Stessa impostazione di `Garoth93/montagna-360` (Cresta: Strava, widget) e
`Garoth93/tessere-IOS` (procedura TestFlight e backup iCloud descritte nel
suo CLAUDE.md).

## Vincoli fissi

- Nativo vero: Swift/SwiftUI. Niente WebView, niente cross-platform, nessuna
  dipendenza esterna.
- Nessun `.xcodeproj` committato: generato in CI da `apps/QuackRun/project.yml`
  con XcodeGen.
- Mai committare segreti (client id/secret Strava, token), certificati,
  profili, Team ID. Credenziali Strava: inserite nell'app (Impostazioni ›
  Strava, Keychain, hanno la precedenza) oppure dai secrets facoltativi
  `STRAVA_CLIENT_ID` / `STRAVA_CLIENT_SECRET` passati a `xcodebuild` → `Info.plist`.
- **Privacy**: mai committare allenamenti, backup o dati dell'utente. Test solo
  con dati sintetici.
- Non modificare impostazioni della repo o secrets: spiegare all'utente cosa
  configurare.

## Struttura

| App | Package logica | Bundle ID | Target |
|-----|----------------|-----------|--------|
| QuackRun | QuackCore | `com.garoth93.quackrun` (+ `.widgets`) | iOS 26.0 |

App Group `group.com.garoth93.quackrun` (app + widget), container iCloud
`iCloud.com.garoth93.backup` (solo app), HealthKit (solo app). Spuntati a mano
su developer.apple.com sugli App ID (l'API non può assegnarli).

### Architettura a specie

- Una creatura è una `Species` (`packages/QuackCore/Sources/QuackCore/Species.swift`):
  solo dati — nome, soglie e nomi dei livelli, sport che la nutrono
  (`SportCategory`), regole della fame (`HungerRules`), nomi degli umori,
  frasi per umore, accessori (`AccessoryRule`: slot + `Condition` su meteo,
  mesi, giorno, traguardi), regola di sblocco (`UnlockRule`).
- `PetEngine` è l'unica logica (cuori, umore, livello che non scende mai,
  livello manuale, accessori uno per slot, frasi a rotazione ogni 2 ore,
  sblocchi, statistiche, notifiche di fame, date della timeline del widget).
  Non conosce nessuna specie in particolare.
- Stato separato per specie: `AppData.species[id]` (`SpeciesState`: km,
  livello raggiunto, livello manuale, ultimo pasto da attività / manuale,
  coccola, nome). Attività condivise (`ActivityRecord`), ognuna mangia le sue
  categorie; contano solo quelle della sorgente scelta (Strava o Salute).
- Disegni separati dalla logica (`apps/QuackRun/Shared/CreatureArt.swift`):
  `CreatureArt` disegna a livelli su una tela 200×200 (base, faccia per
  umore, accessori). `DuckArt` è vettoriale (SwiftUI). Immagini PNG/SVG con
  trasparenza in `Shared/Art.xcassets` con i nomi documentati in
  `CreatureArt.swift` sostituiscono il vettoriale senza toccare la logica.
- **Aggiungere una specie**: un file in `QuackCore/Sources/QuackCore/Species/`
  + una riga in `SpeciesCatalog.all`; i disegni come immagini in
  `Art.xcassets` (nessun codice) oppure vettoriali (un file `XxxArt.swift` +
  una riga in `CreatureArtRegistry.vector`). `SpeciesCatalog.upcoming` elenca
  gli slot "in arrivo" della galleria (solo regole di sblocco).

### Paperella (specie 1, `Species/Duck.swift`)

Corsa e bici; livelli Uovo 0, Anatroccolo 20, Paperella 150, Anatra 500,
Maratoneta 1000 km; cuori 3/2/1/0 sotto 20/44/68 ore dall'ultimo pasto, +1 con
una coccola nelle 24 ore; accessori: pioggia → impermeabile (+ cappello),
dicembre–marzo → sci, ≥25° → occhiali, ≤8° → sciarpa, domenica → maglia da
gara, dopo la maratona di Copenhagen (9 maggio 2027, `Milestone.copenhagen`,
modificabile in Impostazioni › Traguardi) → medaglia.

### Dati e widget

- `AppData` vive nel file `quackrun-data.json` dell'App Group
  (`Shared/SharedStore.swift`): ogni modifica è read-modify-write coordinata
  (`NSFileCoordinator`), così i pulsanti del widget (`FeedPetIntent`,
  `CuddlePetIntent` in `Shared/PetActions.swift`) e l'app non si sovrascrivono.
- Strava: `StravaClient` (token, refresh, limiti di richieste, da Cresta) +
  `StravaActivitySync` (solo l'elenco attività, 200 per pagina: alla prima
  connessione legge tutto lo storico e la creatura parte dal livello giusto;
  poi solo le nuove). Token nel Keychain dell'app (il widget non ne ha bisogno).
  Redirect `quackrun://localhost/strava` (Callback Domain `localhost`).
- Ripiego: Salute (`HealthService`, allenamenti di corsa/bici).
- Meteo: Open-Meteo orario per 3 giorni, posizione scelta o partenza
  dell'ultima attività; il widget usa l'ora giusta di ogni voce della timeline.
- Background: `BGAppRefreshTask` `com.garoth93.quackrun.sync` (Strava, meteo,
  widget, notifiche, backup).
- Widget `QuackRunPet`: small, medium (pulsanti Mangia/Coccola), lock screen
  circolare/rettangolare (faccina + cuori) e inline.

### Backup iCloud Drive

Come tessere/Cresta: container condiviso `iCloud.com.garoth93.backup`,
sottocartella `QuackRun` (File › iCloud Drive › Backup › QuackRun).
`QuackRun-backup-yyyy-MM-dd.json` (ultimi 30) + `QuackRun-backup-latest.json`
con lo stato di ogni specie, attività e impostazioni. Mai token o credenziali.
Dopo le modifiche (8 s), in background, nel refresh in background; un'app
vuota non sovrascrive; ripristino da Impostazioni e guidato al primo avvio.
`QuackRun.sideload.entitlements` solo App Group (per `build-ipa.yml`).

## Convenzioni di codice

- Swift 5 language mode, tools-version 5.9 nel package.
- Logica nel package con test; nell'app solo UI e glue.
- Stringhe UI in italiano. Target iOS 26.0.
- Commit piccoli e descrittivi; niente identificatori di modello AI nei commit.

## CI

| Workflow | Cosa fa |
|----------|---------|
| `test-linux.yml` | `swift test` del package in Docker `swift:6.0-noble` |
| `build-simulator.yml` | build per Simulator, errori di compilazione |
| `build-ipa.yml` | `.ipa` non firmato (Sideloadly) |
| `testflight.yml` | archive firmato + upload TestFlight; push su `main`/`claude/**` (solo `apps/`, `packages/`), manuale, ogni ~60 giorni |

TestFlight: secrets `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`,
`APPLE_TEAM_ID` (stessi di Cresta/Tessere); build number = `github.run_number`;
`MARKETING_VERSION` si alza a mano in `project.yml`.

## Regole di lavoro (per Claude)

1. Dopo ogni push controllare la CI e correggere fino a build verde; riportare
   l'esito reale con il link al run.
2. Non si vede l'interfaccia: nelle scelte grafiche ambigue usare il
   comportamento standard e dire cosa verificare sul telefono.
3. Test in locale: `docker run --rm -v "$PWD":/src -w /src swift:6.0-noble swift test --package-path packages/QuackCore`
