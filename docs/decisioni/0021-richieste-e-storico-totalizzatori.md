# ADR-0021 — Richieste future e storico dei totalizzatori

- **Data:** 2026-12-17
- **Owner:** Marco Cipriani
- **Stato:** Accepted
- **Contesto correlato:** [ADR-0019](./0019-app-check-e-perimetro-web.md), [`totalizzatori.dart`](../../lib/features/dashboard/domain/totalizzatori.dart), `firestore.rules`

## Contesto

Servono le ferie già chieste o approvate, scalate dal monte residuo, e i
totalizzatori dei mesi passati. Prima esisteva una sola fotografia del portale,
sovrascritta a ogni aggiornamento.

## Decisione

**Una richiesta è una giornata.** Sta in `users/{uid}/timesheets/{dateId}` con
`requestStatus` `requested` o `approved`. È *pianificata* se è futura o ancora
in attesa, e allora resta fuori da ore, buoni pasto e contatori. Passata la
data, una richiesta approvata diventa consuntivo da sola. Una richiesta
respinta si elimina.

**Lo storico è un documento per mese**, `users/{uid}/private/portale_YYYY-MM`,
scritto nello stesso batch di `private/portale`. Il mese viene dal periodo
dichiarato, poi dalla data di aggiornamento, poi dalla data corrente.

**Il monte ferie** è fruite più residue del portale. Dalle residue si tolgono
le ferie con data successiva all'aggiornamento e quelle in attesa.

## Conseguenze

- Nessuna nuova collezione, indice o regola: `private/{docId}` è già
  riservato al proprietario.
- Aggiornando il portale, le ferie già conteggiate lì non si scalano due volte.
- Lo stato è un registro personale: l'app non invia richieste al portale.
- Le versioni precedenti dell'app ignorano `requestStatus` e contano una
  giornata futura di smart working nel mese.

## Alternative scartate

- **Collezione `requests` separata**: andrebbe copiata nel cartellino alla
  data, con due sorgenti da tenere allineate.
- **Array dei mesi dentro `portale`**: ogni salvataggio riscriverebbe tutto lo
  storico.
