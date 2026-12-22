# Microanimazioni e feedback aptico

**Implementato il 22 dicembre 2026, da provare su dispositivo.** Il piano
riguarda l’intera app. Le durate sono ipotesi per Chigio Time, da regolare
dopo le prove su iPhone e Android fisici descritte in fondo.

## Obiettivo

Capire subito se il gesto è stato ricevuto, se l’operazione è ancora in corso e
che cosa è cambiato. Una timbratura riuscita merita più attenzione di un cambio
di scheda. Un aggiornamento arrivato da un altro dispositivo deve restare silenzioso.

Le linee guida Apple su [movimento](https://developer.apple.com/design/human-interface-guidelines/motion)
e [feedback aptico](https://developer.apple.com/design/human-interface-guidelines/playing-haptics)
suggeriscono risposte brevi, legate al gesto, riconoscibili e facoltative.
Per [accessibilità](https://developer.apple.com/design/human-interface-guidelines/accessibility)
ogni esito deve restare comprensibile anche senza movimento o vibrazione.

## Stato attuale

- [Haptics](../../lib/core/utils/haptics.dart) avvolge l’app nel `builder`
  di `MaterialApp`. Il comando chiama `Haptics.confirmation(context)` prima
  di attendere la scrittura e riceve una callback che invia al più un
  `lightImpact`. La callback vibra solo se il gesto era un tocco, nessun tasto
  era premuto e la preferenza locale `chigio_haptics` è attiva (default sì).
  Mouse, tastiera, echi remoti e nuovi tentativi non vibrano.
- In Profilo → Impostazioni, sotto Tema, l’interruttore **Feedback aptico**
  salva quella preferenza. Se il salvataggio fallisce torna al valore
  precedente e mostra “Preferenza non salvata. Riprova.”
- Sono stati tolti gli impulsi su cambio scheda, voci del Profilo, quarti di
  corsa del cursore e impatto forte prima dell’esito.
- [AppTappable](../../lib/shared/widgets/app_tappable.dart) scala al 98% in
  90 ms e torna in 120 ms; con “Riduci movimento” non scala.
- `MotionSwap` in [app_motion.dart](../../lib/app/theme/app_motion.dart)
  dissolve tra due valori in 160 ms. Durante la dissolvenza solo il valore
  nuovo riceve tocchi e semantica; con “Riduci movimento” il cambio è
  immediato. Lo usano Home, Pomodoro, Progetti, Stipendio, Percorsi e Galleria
  Chigio. Le altre durate fisse passano da `context.motion(ms)` (140–180 ms).
- Timbratura: oltre il 90% della corsa l’etichetta diventa “Rilascia”.
  `startTurn`, `startPause` ed `endPause` restituiscono `Future<bool>` dopo il
  salvataggio locale; `confirmTimerChange` conferma solo se il cambio è
  accettato e mostra un errore senza impulso. Finché manca l’eco del server
  l’hero mostra “Da sincronizzare”. L’invito sul cursore è un solo movimento
  di 360 ms all’apertura. Chiudere la scelta della banca ore senza confermare
  non conferma l’uscita.
- Cartellino: `saveDayBatch` si ferma al primo errore e conferma solo quando
  ha salvato tutte le giornate senza saltarne. Un periodo mostra
  “N salvate · N già presenti · N fallite”. In caso di errore il foglio resta
  aperto con il giorno fallito e le giornate non tentate.
- Accesso: email e password non valide portano il focus sul campo da
  correggere e conservano i dati inseriti.

## Regole comuni

| Evento | Risposta visiva | Risposta tattile |
|---|---|---|
| Pressione su pulsante personalizzato | Scala al 98% in 90 ms, ritorno in 120 ms anche se si annulla | Nessuna |
| Selezione tra valori discreti | Evidenza locale in 140 ms, direttamente sul valore scelto | Un tocco leggero solo per selezioni tattili importanti e definitive |
| Espansione di un dettaglio | Altezza e opacità in 180 ms, punto di lettura fermo | Nessuna |
| Azione in corso | Controllo disabilitato subito, indicatore nella stessa area | Nessuna |
| Conferma significativa | Icona e testo di esito in 160 ms | Un solo impulso breve se previsto per quel gesto |
| Errore o risultato parziale | Messaggio persistente vicino all’azione, causa e possibilità di riprovare | Nessun impulso di successo |

Usare le transizioni native per ritorno, finestre, selettori e fogli. Conservare
il feedback di sistema senza sovrapporne un secondo. Nessuna animazione deve
ritardare l’azione, bloccare il gesto successivo o ricominciare a ogni rebuild.

## Applicazione per schermata

| Schermata | Intervento | Aptica dell’app |
|---|---|---|
| Avvio e caricamento | Geometria stabile, un solo respiro lento. Mostrare i dati appena disponibili, senza tempo minimo dello skeleton | Nessuna |
| Accesso e onboarding | Espandere il modulo email in 180 ms. Indicare il campo da correggere, mantenere il focus e i dati | Nessuna |
| Navigazione, indietro e pannelli | Apertura immediata, indicatore della scheda in 160–200 ms. Conservare scorrimento e selezione | Nessuna, anche su scheda già attiva |
| Home, ingresso e uscita | Il cursore segue il dito. Al 90% cambia l’etichetta. Rilascio sotto soglia, annullamento e selezione orario non confermano il turno | Una conferma leggera al cambio di stato accettato, senza impulsi intermedi |
| Pause, ripresa e lavoro da remoto | Cambiare il solo stato interessato in 160 ms. Lasciare fermi i numeri a ogni tick | Una conferma sul comando riuscito |
| Widget, contatori, totalizzatori e percorsi | Espandere la card in posizione. Evidenziare il punto di rilascio durante il riordino | Un tocco al rilascio solo se cambia posizione |
| Cartellino, richieste e import | Evidenziare il giorno selezionato. Dopo il salvataggio mostrare i giorni aggiornati, saltati e falliti | Una conferma per salvataggio completo con modifiche, mai per singola riga |
| Progetti e Pomodoro | Transizione locale tra fermo, attivo e pausa. Nessun movimento continuo del quadrante a riposo | Una conferma su avvio o stop manuale, nessuna sui tick o in aggiunta alle notifiche |
| Social, gruppi e inbox | Aggiornare in posizione preferito, invito e stato di lettura. Annullare la modifica visiva se il server rifiuta | Nessuna per feed, filtri, lettura o inviti ricevuti |
| Stipendio | Inserire o aggiornare solo la riga dell’accredito. Evitare contatori animati sugli importi | Una conferma al salvataggio manuale riuscito |
| Profilo, impostazioni, notifiche e CCNL | Stato del controllo immediato. Errori vicino al campo, nessun salto dello scroll | Nessuna sulle voci di menu o sui controlli di sistema |
| Statistiche e SAU | Sostituire valori e grafico insieme al cambio di periodo, mantenendo scala e intestazione leggibili | Nessuna |
| Galleria Chigio | Dissolvenza di 150 ms tra pose già disponibili. Niente rimbalzo continuo | Nessuna |

## Vincoli tecnici

1. Riutilizzare [app_motion.dart](../../lib/app/theme/app_motion.dart) e
   [haptics.dart](../../lib/core/utils/haptics.dart). Portare le chiamate
   dirette della Home nel secondo. Evitare un impulso automatico su ogni
   `AppTappable`. L’esito appartiene al comando che ha originato il gesto.
2. Con “Riduci movimento” eliminare scale, spostamenti, inviti animati e
   pulsazioni. Aggiornare subito testo, semantica e stato selezionato. Se la
   preferenza cambia durante l’animazione, fermare anche i controller già attivi.
3. Prevedere in Profilo un interruttore locale “Feedback aptico”, indipendente
   da “Riduci movimento”. Rispettare le impostazioni del dispositivo. Su Web e
   PWA il funzionamento deve essere completo anche senza vibrazione. Niente
   simulazioni prolungate, né impulsi da mouse o tastiera.
4. Per il timer distinguere salvataggio locale e sincronizzazione secondo
   [ADR-0017](../decisioni/0017-sincronizzazione-timer-offline.md). Un esito
   locale può confermare il comando con “Da sincronizzare”. L’eco remoto,
   un nuovo tentativo automatico e il ripristino non producono un secondo impulso.
   Se l’utente chiude la scelta della banca ore senza confermare, nessun successo.

## Sequenza di lavoro e prove

1. **Home e componenti condivisi.** Provare prima la timbratura. Confrontare
   la risposta attuale con un solo impulso leggero. Testare trascinamento
   avanti e indietro, annullamento, pressione lunga, doppio tocco, errore,
   persistenza offline e ritorno online. Contare le chiamate al canale aptico.
2. **Flussi frequenti.** Barra, Cartellino, Pomodoro e impostazioni. Verificare
   che nessun cambio pagina attenda una transizione, che un intervallo di dieci
   giorni generi al massimo una conferma e che zero scritture ne generino zero.
3. **Restanti schermate.** Applicare la matrice, poi provare con iPhone e Android
   fisici, PWA e desktop. Ripetere con VoiceOver o TalkBack, testo grande,
   movimento ridotto e aptica disattivata. Verificare anche focus da tastiera.
4. **Criterio di accettazione.** In modalità profile confrontare gli stessi
   gesti prima e dopo, a parità di dispositivo. Controllare frame lenti,
   assenza di animazioni decorative a riposo, comprensibilità senza aptica e
   assenza di impulsi doppi. Annotare separatamente il giudizio sul comfort
   dopo dieci azioni consecutive. Un emulatore non valuta l’intensità fisica.
