# QuackRun

Tamagotchi per iPhone: una creatura che vive dei tuoi allenamenti. La prima è
la **paperella**: mangia i chilometri di corsa e bici da Strava, cresce di
livello (Uovo → Anatroccolo → Paperella → Anatra → Maratoneta con fascia), si
veste col meteo e si intristisce se salti un paio di giorni.

## Cosa fa

- **Casa** — la creatura animata, cuori (0–4) e umore, frasi a rotazione
  (tocca la nuvoletta per la prossima), pulsanti *Mangia* e *Coccola*,
  chilometri verso il prossimo livello, ultimo pasto, serie di giorni, meteo.
- **Allenamenti** — countdown alla maratona di Copenhagen, grafico degli
  ultimi 7 giorni, totali, ultimi pasti.
- **Galleria** — le specie: livelli, umori, accessori; quelle future sono
  bloccate e mostrano il traguardo che le sblocca.
- **Impostazioni** — creatura attiva, nome, livello automatico o a mano,
  sorgente (Strava o Salute), meteo, traguardi, notifiche, backup iCloud.
- **Widget** — piccolo e medio con i pulsanti *Mangia* e *Coccola* (senza
  aprire l'app), schermata di blocco con faccina e cuori.
- **Notifiche** — quando ha fame e quando è triste (mai di notte).

## Regole della paperella

| Cuori | Quando |
|-------|--------|
| 3 | ultimo pasto meno di 20 ore fa |
| 2 | meno di 44 ore |
| 1 | meno di 68 ore |
| 0 | oltre |
| +1 | coccola nelle ultime 24 ore |

Umore: 0 Triste, 1 Affamata, 2 Tranquilla, 3 Felice, 4 Felicissima.
Livelli sui km totali, non scendono mai: Anatroccolo 20, Paperella 150,
Anatra 500, Maratoneta 1000.
Accessori: pioggia → impermeabile giallo, ≥25° → occhiali da sole, ≤8° →
sciarpa, dicembre–marzo → sci, domenica → maglia da gara, dopo Copenhagen
(9 maggio 2027, modificabile) → medaglia.

## Installare

TestFlight: ogni push su `main` o `claude/**` che tocca l'app carica una build
(`testflight.yml`). Serve la configurazione una volta sola (App ID, App Group,
container iCloud, scheda App Store Connect, secrets `ASC_*` e `APPLE_TEAM_ID`):
vedi `CLAUDE.md`.

## Collegare Strava

1. Su <https://www.strava.com/settings/api> (la stessa applicazione di Cresta
   va bene) l'**Authorization Callback Domain** deve essere `localhost`.
2. Nell'app: Impostazioni › Allenamenti › Strava › incolla **Client ID** e
   **Client Secret** › *Salva credenziali* (restano nel portachiavi, mai nel
   backup). In alternativa i secrets facoltativi `STRAVA_CLIENT_ID` /
   `STRAVA_CLIENT_SECRET` della repo.
3. *Collega Strava*: legge tutto lo storico e la creatura parte dal livello
   giusto, poi aggiorna da sola.

Se Strava non va: Impostazioni › Sorgente › Salute.

## Aggiungere una creatura

Un file di definizione in `packages/QuackCore/Sources/QuackCore/Species/`
(registrato in `SpeciesCatalog.all`) e i suoi disegni: immagini a livelli in
`apps/QuackRun/Shared/Art.xcassets` (nomi in `CreatureArt.swift`) oppure
vettoriali come `DuckArt.swift`. Logica, widget, notifiche, backup e Strava
non cambiano.
