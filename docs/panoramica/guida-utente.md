# Guida utente

Questa pagina descrive i flussi principali senza richiedere conoscenze del
codice o di Firebase.

## Primo accesso

1. Accedi con Google oppure email e password.
2. Completa il profilo contrattuale.
3. Seleziona `Dipartimento/Struttura`.
4. Scegli esplicitamente la sede; la sede consigliata viene mostrata per prima
   ma non è preselezionata.
5. Configura orario, soglia buono pasto e cap mensili.

Se il catalogo PCM cambia e l’associazione precedente non è più valida, l’app
chiede soltanto struttura e sede: non ripete l’intero onboarding.

## Registrare una giornata

### Presenza

- Dalla Home avvia l’entrata con il controllo di timbratura.
- Durante il turno registra pausa pranzo, pausa breve o permesso.
- L’Home aggiorna uscita prevista, ore nette e soglie.
- A fine turno registra l’uscita; il risultato confluisce nel Cartellino.

Una giornata non chiusa entro le 21:00 diventa `Incompleta`: puoi registrare
l’uscita corretta oppure ignorare la giornata senza salvarla.

### Smart working

Usa l’azione Smart working per creare una giornata standard da remoto. È una
dichiarazione personale, non una timbratura sul sistema ufficiale.

### Giorni passati

Dal Cartellino puoi:

- aggiungere presenza, smart working, ferie o permesso;
- registrare più intervalli di lavoro e permessi orari nella stessa giornata;
- coprire un deficit con un permesso;
- modificare causale, note e dati di privacy;
- importare un CSV dopo aver controllato anteprima, sostituzioni e righe
  rifiutate.

## Leggere il Cartellino

Sono disponibili cinque viste:

- **Giorno** per il dettaglio e la modifica;
- **Lista** per scorrere rapidamente il mese;
- **Settimana** per confrontare sette giorni;
- **Mese** per il calendario;
- **Anno** per una lettura compatta dello storico.

Il riepilogo mensile separa ore lavorate, maggior presenza, Art.9, SLI, SBO,
OP, deficit e buoni pasto.

## Personalizzare la Home

La timbratura resta sempre visibile. I widget secondari possono essere
mostrati, nascosti, ordinati o messi in evidenza.

Con zero widget aggiuntivi compare `Costruisci la tua Home`. Dopo il primo
widget la card grande viene sostituita dal comando compatto
`Modifica widget`.

### Obiettivo del mese

Il widget dice quanta maggior presenza fare ogni giorno per completare Art.9,
SLI e SBO entro fine mese. Le righe si sommano: `Art.9 + SLI` comprende
entrambi.

- Tocca un tetto per escluderlo, per esempio SBO nei mesi in cui non ti serve.
  La scelta resta salvata finché non la cambi.
- Festivi, ferie, assenze e smart working già nel Cartellino sono esclusi. Se
  farai altro smart working, togli quei giorni con `−`: quando li registri, il
  conto si aggiorna da solo.
- A turno iniziato vedi a che ora uscire oggi. `Previsione per giorno` stima
  l’uscita dei giorni successivi dai tuoi orari tipici del mese.

## Colleghi e notifiche

La sezione Colleghi mostra gli utenti della stessa amministrazione e permette
di creare gruppi, contattare un collega o invitarlo a un caffè.

Ogni notifica resta nell’inbox anche quando:

- il dispositivo non ha un token push;
- la push è soppressa dal periodo Non disturbare;
- la consegna fallisce.

Le push sono disponibili su Android, iOS, macOS e Web. Windows e Linux
continuano a funzionare senza push.

## Dati personali e fonti ufficiali

- I dati di Chigio Time sono stime e registrazioni personali.
- Il portale istituzionale resta autorevole per presenze, residui e
  liquidazioni.
- L’app non invia richieste di autorizzazione.
- Le note sensibili non devono essere usate per archiviare documentazione
  sanitaria o credenziali.

## In caso di problema

- Un messaggio `Riprova` indica un errore reale; non equivale a “nessun dato”.
- Offline, l’app usa dati validi in cache quando disponibili.
- Un profilo non disponibile per errore di rete non viene trattato come nuovo
  utente.
- Per problemi di ricezione push, usa `Invia notifica di prova` nelle
  preferenze.

_Ultima revisione: 2026-07-29._
