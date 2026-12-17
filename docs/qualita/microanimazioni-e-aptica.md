# Microanimazioni e feedback aptico

**Proposta da provare su dispositivo, 17 dicembre 2026.** Il piano riguarda
l’intera app. Le durate sono ipotesi per Chigio Time, da regolare dopo le prove.

## Obiettivo

Capire subito se il gesto è stato ricevuto, se l’operazione è ancora in corso e
che cosa è cambiato. Una timbratura riuscita merita più attenzione di un cambio
di scheda. Un aggiornamento arrivato da un altro dispositivo deve restare silenzioso.

Le linee guida Apple su [movimento](https://developer.apple.com/design/human-interface-guidelines/motion)
e [feedback aptico](https://developer.apple.com/design/human-interface-guidelines/playing-haptics)
suggeriscono risposte brevi, legate al gesto, riconoscibili e facoltative.
Per [accessibilità](https://developer.apple.com/design/human-interface-guidelines/accessibility)
ogni esito deve restare comprensibile anche senza movimento o vibrazione.

## Da dove partiamo

- [AppTappable](../../lib/shared/widgets/app_tappable.dart) riduce il controllo
  al 96% per 110 ms. [FloatingNav](../../lib/shared/widgets/floating_nav.dart)
  sposta la selezione in 200 ms. La [shell](../../lib/shared/widgets/main_shell_screen.dart)
  invia un impulso anche quando si cambia scheda da tastiera.
- [TimbraturaHero](../../lib/features/dashboard/widgets/timbratura_hero.dart)
  invia un impulso all’inizio del trascinamento, altri al passaggio di ogni
  quarto e un impatto forte prima di conoscere l’esito. Con una corsa completa
  si può arrivare a sei impulsi. Anche la pressione lunga ne genera uno.
- Il [Cartellino](../../lib/features/timesheet/presentation/timesheet_screen.dart)
  conferma i salvataggi. Nel caso di un periodo può farlo anche se tutti i
  giorni sono già occupati. Il [Profilo](../../lib/features/profile/presentation/profile_screen.dart)
  usa un impulso leggero sulle voci di menu.

## Regole comuni proposte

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
