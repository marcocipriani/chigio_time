# Roadmap

Stato al 2026-07-29. La versione Web pubblicata è `2026.7.22+22`.
Questa pagina contiene soltanto lavoro futuro o rischi ancora aperti; lo
storico delle consegne è nel [changelog](./CHANGELOG.md).

## Stato corrente

Sono operative:

- autenticazione, onboarding e profilo PCM;
- Home con timer, pause, widget e sincronizzazione multi-device;
- Cartellino a cinque viste, segmenti giornalieri, assenze, CSV e PDF;
- Progetti e Pomodoro;
- Colleghi, gruppi, preferiti e inbox notifiche;
- Stipendio e reminder;
- catalogo PCM remoto con fallback Drift e bundled;
- bootstrap Web cache-first e cache Drift/WASM.

Non esiste uno sprint successivo approvato.

## Handoff in sospeso

### Import Zucchetti 2026 + totalizzatori (2026-12-16)

Richiesta utente: importare timbrature 2026 e totalizzatori portale per
Marco Cipriani (`marcocipriani.pcm@gmail.com`, account dallo storico repo:
riconfermare), sincronizzare, report incongruenze.

Fatto:

- `scripts/import_zucchetti.mjs` (commit `d0d94ff`, `06cd1dd`): dry-run di
  default, `--apply` scrive, `--offline` solo controlli CSV. Scrive
  `users/{uid}/timesheets/{dateId}` (merge, `sli/sbo` esistenti non toccati) e
  `users/{uid}/private/portale` cancellando il legacy `portaleJson`.
- Input locali, fuori da git (dati HR personali):
  `~/Downloads/ZucchettiFattoBene - 2026.csv`,
  `~/Downloads/portale-2026-12-16.json` (periodo assunto "Dicembre 2026").
- Report offline consegnato: 242 giorni passati, extra calcolato =
  maggior presenza Zucchetti su ogni giorno. Incongruenze: 4/3 buono 0 con
  uscita oltre minimo BP; 29/4 uscita `18.12`; 16/10 giornata vuota; ferie CSV
  40 vs portale 30+4 fest. soppresse; portale fruito 30 > spettanza 26 con
  residuo AC 26; ferie dicembre CSV 2 vs portale 1; buoni/maggior presenza
  dicembre sfasati di oggi (portale fermo al 15/12).

Manca:

1. Chiave service-account (`SA_KEY`, progetto `chigio-time-pcm`): non trovata
   su disco, l'utente deve fornirla. Non cercarla oltre senza permesso.
2. Dry-run online → riportare all'utente la sezione "app≠Zucchetti" e
   "presente in app ma non in Zucchetti", poi `--apply` solo dopo ok:
   ```bash
   SA_KEY=/path/key.json node scripts/import_zucchetti.mjs marcocipriani.pcm@gmail.com \
     ~/Downloads/"ZucchettiFattoBene - 2026.csv" ~/Downloads/portale-2026-12-16.json
   ```
3. Se il report segnala `sli+sbo > nuovo extra`: `migrate_straordinario.mjs`.
4. A import chiuso: spostare questo blocco nel changelog.

## Decisioni di prodotto aperte

| Tema | Decisione richiesta | Rischio se rinviata |
|---|---|---|
| Membership PCM | invito, allowlist o altra autorità server | un nuovo account può dichiararsi PCM |
| Dati privati | trasformare `isPrivate` in ACL reale o mantenerlo convenzione UI | aspettative di privacy superiori alle rules |
| Offline write | coda esplicita per scritture fallite | azioni locali possono richiedere retry manuale |
| Runtime Functions | migrazione da Node 20 prima della dismissione | build/deploy backend bloccati |
| Notifiche Apple | chiave APNs e smoke su build firmata | infrastruttura verde senza prova di ricezione |

## Backlog candidato

### Cartellino e CCNL

- calcolo personale di malattia/comporto e residui;
- ferie e festività soppresse con maturazione;
- import da terminali esterni;
- promemoria e chiusura cartellino mensile;
- ricerca full-text nel lettore CCNL.

### Home e dati

- import automatico dei totalizzatori dal portale, solo con integrazione
  autorizzata;
- riconciliazione buoni pasto;
- visibilità più esplicita del BOE nelle barre;
- coda sync offline osservabile.

### Progetti e stipendio

- stop/finalizzazione Pomodoro con uscita dal turno;
- trasferimento ownership progetto in UI;
- statistiche focus;
- stima netto fiscale e confronto cedolini;
- allegato cedolino e export storico.

### Piattaforma

- smoke autenticati Web e push;
- test comportamentali delle Firestore Rules con Emulator;
- PWA install/offline feedback;
- telemetria strutturata al posto dei catch silenziosi residui.

## Fuori scopo

| Area | Motivo |
|---|---|
| Workflow autorizzativo PA | l'app è un registro personale |
| Timbratura tornelli o QR | richiede integrazione con sistemi fisici |
| Scraping NoiPA | manca un'API ufficiale e il flusso è fragile |
| Consulenza normativa CCNL | i contenuti sono supporto personale |

Ogni item promosso a lavoro pianificato deve avere criterio di accettazione,
owner e test prima dell'implementazione.

_Ultima revisione: 2026-07-29._
