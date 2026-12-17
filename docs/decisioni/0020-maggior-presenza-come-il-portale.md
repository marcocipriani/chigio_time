# ADR-0020 — Maggior presenza e buoni pasto come il portale

- **Data:** 2026-12-17
- **Owner:** Marco Cipriani
- **Stato:** Accepted
- **Contesto correlato:** [ADR-0007](./0007-banca-ore-esonero.md), [ADR-0018](./0018-permessi-orari-nella-giornata.md), [`monthly_balance.dart`](../../lib/features/timesheet/domain/monthly_balance.dart)

## Contesto

Il confronto di un anno intero di giornate con il cartellino del portale
presenze ha mostrato scarti sistematici: un buono pasto in meno in un mese con
assemblea, maggior presenza in eccesso dopo un permesso di fine giornata,
uscite anticipate ignorate, e tutta la maggior presenza assegnata alla banca
ore. Cartellino, Home, statistiche e PDF sommavano inoltre ciascuno per conto
proprio.

## Decisione

Il portale fa fede. Le regole vivono nel dominio e le schermate le usano tutte:

1. **Buono pasto** — contano i minuti lavorati più le causali equiparate al
   lavoro, cioè assemblea e servizio esterno (`DailyTimesheet.earnsMeal`).
   Visita specialistica ed esonero da banca ore non contano.
2. **Copertura dopo l'ultima uscita** — completa l'orario dovuto ma non produce
   maggior presenza. Prima dell'entrata o dentro lo span invece sì. Il
   servizio esterno è lavoro e non ha questo limite.
3. **Uscita anticipata** — il debito di un giorno scala la maggior presenza del
   mese, prima o dopo che sia maturata.
4. **Ripartizione** — in ordine di data si riempiono Art. 9, straordinario
   liquidato, banca ore; oltre i tetti resta l'eccedenza (`monthlyOvertime`).
5. **Ripartizione impostata** — `overtimeSplitSet` dichiara che `sliMins` e
   `sboMins` sono stati scelti dall'utente o letti dal portale. Senza il
   marcatore quei campi si ignorano: le versioni precedenti scrivevano tutto
   l'extra in `sboMins` senza chiedere.
6. **Ore mancanti del mese** — festivi, ferie e assenze di giornata intera non
   sono ore dovute (`monthlyDeficitBefore`).
7. **Spostamento sede** — è un segmento `spostamento` che non cambia il
   calcolo: lo span lo conta già come lavorato. Serve alle statistiche.

## Conseguenze

- La ripartizione di un giorno dipende dal resto del mese e si calcola in
  lettura: il timer non la salva più.
- Il saldo banca ore in Home somma solo i giorni successivi all'aggiornamento
  del portale, che comprende già i precedenti.
- L'equiparazione di assemblea è verificata su una giornata reale; quella del
  servizio esterno è un'assunzione, da confermare al primo caso.
- Il portale può attribuire diversamente qualche minuto fra Art. 9 e le altre
  voci nei mesi con un'uscita anticipata; i totali mensili coincidono.
- Le giornate già salvate si ricalcolano solo quando vengono modificate.

## Alternative scartate

- **Salvare la ripartizione a fine turno**: una correzione a inizio mese
  renderebbe sbagliati tutti i giorni seguenti.
- **Togliere ogni maggior presenza da copertura**: contraddetto dalle giornate
  con permesso prima dell'entrata, dove il portale la riconosce.
