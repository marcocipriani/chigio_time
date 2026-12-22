# Entità: `TimerState`

> Stato del cronometro di turno visualizzato in dashboard.
> Persiste su `SharedPreferences` ad ogni transizione e viene ripristinato
> all'avvio se la data salvata è **oggi** (sopravvive ai riavvii mid-day).
> Viene consolidato in un `DailyTimesheet` al termine del turno.

## Definizione

`lib/features/dashboard/presentation/timer_provider.dart`

Il protocollo di riconciliazione è normativo in
[ADR-0017](../decisioni/0017-sincronizzazione-timer-offline.md).

```dart
enum WorkState { notStarted, working, paused, completed, abandoned }
enum PauseType { none, lunch, short, leave }

class TimerState {
  final WorkState status;
  final DateTime? startTime;
  final DateTime? currentPauseStart;
  final PauseType currentPauseType;
  final int totalStandardPauseMins;   // pause brevi/caffè
  final int totalLeavePauseMins;      // permessi brevi (Art. 35)
  final int totalLunchPauseMins;      // pausa pranzo
  final int standardWorkMins;         // letto da UserProfile.standardDailyMins
  final int exitNotifMins;            // minuti prima uscita prevista; 0 = off
  final DateTime currentTime;         // tick ogni 1 secondo
  final DailyTimesheet? lastCompletedShift; // popolato dopo endTurn()
  final bool pendingSync;             // true finché manca l'echo del server
}
```

## Diagramma di stato

```mermaid
stateDiagram-v2
    [*] --> notStarted
    notStarted --> working    : startTurn(t)
    working --> paused        : startPause(type, t)
    paused --> working        : endPause(t)
    working --> completed     : endTurn(t) → DailyTimesheet
    paused --> completed      : endTurn(t) → DailyTimesheet
    completed --> working     : startTurn(t) (nuova giornata)
```

## Calcoli derivati (getter)

| Getter | Formula |
|---|---|
| `expectedExitTime` | `startTime + standardWorkMins + pause brevi + permessi + pranzo + pausa in corso`, più l'eventuale quota forzata da `AppConstants.forcedLunchMins()` (regola 9 ore 3-zone, vedi [daily-timesheet.md](./daily-timesheet.md)) |
| `remainingTime` | `expectedExitTime − currentTime` |
| `exitReminderAt` | se `status == working` e `exitNotifMins > 0`, `expectedExitTime − exitNotifMins`; altrimenti `null` |
| `isShiftActive` | `status == working ∥ status == paused` |

## Persistenza (SharedPreferences)

Chiavi salvate ad ogni transizione:

| Chiave | Tipo | Significato |
|---|---|---|
| `timer_date` | String | `YYYY-MM-DD` del turno attivo |
| `timer_status` | String | `WorkState.name` |
| `timer_startTime` | String | ISO 8601 |
| `timer_stdPauseMins` | int | totale pause brevi/caffè |
| `timer_leavePauseMins` | int | totale permessi brevi (Art. 35) |
| `timer_lunchPauseMins` | int | totale pause pranzo |
| `timer_pauseStart` | String? | ISO 8601 se in pausa |
| `timer_pauseType` | String | `PauseType.name` |
| `timer_pendingRemoteSync` | bool | `true` finché lo stato attivo locale non riceve un echo matching confermato dal server |
| `timer_clearPending` | bool | `true` dal momento prima del delete remoto fino al cleanup locale completato |

`_loadTimerState()` è chiamato in `WorkTimer.build()`. Se `timer_date ≠ oggi`,
lo stato salvato viene ignorato (stale da ieri).

## Persistenza Firestore e reminder server-side

`ActiveTimerRepository` converte lo stato attivo nel documento
`users/{uid}/activeTimer/state`. Oltre ai dati del turno salva:

| Campo | Tipo | Significato |
|---|---|---|
| `reminderAt` | `Timestamp?` | scadenza derivata da `exitReminderAt`; assente quando reminder disattivato o turno in pausa |
| `reminderLeadMins` | `int` | anticipo configurato (`exitNotifMins`) usato nel copy della notifica |
| `reminderClaimedAt` | `Timestamp?` | audit scritto dalla Function dopo il claim |

La scheduled Function `exitReminders` esegue ogni minuto una query
collection-group su `activeTimer.reminderAt`, reclama in transazione il doc
`state`, rimuove `reminderAt` e crea una sola inbox deterministica
`users/{uid}/notifications/exit-{date}`. Il campo richiede l'indice
collection-group versionato in `firestore.indexes.json` e distribuito con
`firebase deploy --only firestore:indexes`.

Pause, ripresa, cambio orario/soglia e fine turno aggiornano o eliminano il
reminder remoto. Il client non mantiene più un segnale one-shot
`exitReminderPending` e non crea localmente la notifica.

## Sincronizzazione multi-device

`WorkTimer` ascolta `activeTimer/state`. `RemoteTimerHandshake` usa una
generation monotona e un risultato esplicito apply/no-op/delete-remote per
impedire che uno snapshot o un restore asincrono superato sovrascriva una
mutazione locale più recente. `markLocalMutation()` precede start, pausa e
ripresa; se un vecchio ack viene superato mentre cancella il marker, il marker
pending della nuova mutazione viene riaffermato. `ActiveTimerRepository.updateReminder()` aggiorna i soli campi
derivati soltanto se lo stato remoto coincide ancora con quello atteso.

Sul primo snapshot remoto `null`, prevale soltanto un turno locale attivo e
valido del giorno corrente con `timer_pendingRemoteSync == true`: viene
ripristinato e risincronizzato. Le prefs attive senza marker sono considerate
stale e cancellate. Lo stream include i metadata Firestore: un echo matching
con write pending o proveniente dalla cache è una no-op e non rimuove il
marker; solo l'ack matching confermato dal server lo cancella. Dopo che almeno
uno stato remoto valido è stato osservato, un successivo `null` resta una
cancellazione reale. La generation scarta i risultati asincroni superati.

`ActiveTimerRepository.clear()` attende realmente il delete Firestore. Fine
turno e reset persistono `timer_clearPending`, annunciano il clear
all'handshake, attendono il remoto e solo dopo cancellano le prefs. La guardia
RAM viene attivata prima dell'await che persiste il marker, mentre il delete
parte soltanto dopo la persistenza. Se l'app
termina dopo il delete ma prima del cleanup, il `null` server al riavvio elimina
stato e flag senza resync; un remote non-null non resuscita il turno durante
l'intento di clear: produce invece `shouldDeleteRemote` e un unico retry
awaited dal provider. Dopo successo il marker resta fino al `null`; dopo
fallimento resta persistito e la guardia in-flight viene liberata per il
prossimo evento/riavvio. Un errore del clear avviato nella sessione corrente
rollbacka invece marker persistito e guardia RAM, propaga al chiamante e lascia
lo stato ritentabile.

## Lifecycle

- `WorkTimer.build()`:
  1. Legge `standardWorkMins` da `userProfileStreamProvider` (Firestore).
  2. Legge `exitNotifMins` dal profilo e lo aggiorna anche durante il turno.
  3. Avvia l'handshake col doc remoto e tenta il ripristino locale senza
     sovrascrivere una transizione più recente.
  4. Avvia un `Timer.periodic(1s)` per aggiornare `currentTime`.
  5. Registra `ref.onDispose(() => _ticker?.cancel())`.
- `endTurn()`: salva `DailyTimesheet` su Firestore, chiama `_clearTimerState()`,
  setta `status = completed` con `lastCompletedShift` compilato.

## Gap risolti in v0.2

- ✅ `_ticker` ora cancellato via `ref.onDispose`.
- ✅ `standardWorkMins` letto da profilo utente con `ref.listen`.
- ✅ Stato `completed` aggiunto: dashboard mostra riepilogo post-turno.
- ✅ Persistenza mid-day su `SharedPreferences`.
- ✅ Tick a 1 secondo (era 1 minuto).
- ✅ `totalLeavePauseMins` aggiunto: permessi brevi tracciati separatamente.
- ✅ `PauseType.leave` → `totalLeavePauseMins` (non più sommato a `standardPause`).
- ✅ `exitNotifMins` configurabile da profilo per promemoria uscita prevista.
- ✅ Reminder uscita persistito come `reminderAt`/`reminderLeadMins` e
  prodotto server-side anche ad app chiusa.
- ✅ Handshake multi-device con generation e apply/no-op contro snapshot
  asincroni superati.

> Nota CCNL 2026-06-06: nel CCNL PCM 2016-2018 i permessi brevi sono Art. 35;
> la label "Art.9" resta per compatibilita' app/portale fino a refactor.

`pendingSync` rispecchia `timer_pendingRemoteSync` nello stato e fa comparire
“Da sincronizzare” nell'hero. `startTurn`, `startPause` ed `endPause`
restituiscono `Future<bool>`: `true` solo se la transizione era ammessa dallo
stato corrente e il salvataggio locale è riuscito. Un salvataggio locale
fallito solleva un errore.

_Ultima revisione: 2026-12-22 — `pendingSync` ed esito delle transizioni._
