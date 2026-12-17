# Release Web

Procedura canonica per Firebase Hosting `main`.

## 1. Versione

Aggiornare `version` in `pubspec.yaml` usando CalVer:
`YYYY.M.DD+build`. Allineare la costante mostrata nell'app; il relativo test
impedisce divergenze.

## 2. Gate locale

```bash
flutter pub get
flutter analyze
flutter test
npm test --prefix functions
npm test --prefix scripts
node scripts/check_docs.mjs
flutter build web --release
```

Al termine della compilazione eseguire il controllo dalla radice del progetto.

```bash
node scripts/check_web_release.mjs --prepare
```

Il controllo confronta la versione con `pubspec.yaml`, verifica che la pagina
generata includa il bootstrap locale e riconosce il vecchio skeleton separato
nel JavaScript. Con `--prepare` aggiunge all’URL di `main.dart.js` nell’HTML
compilato le prime 16 cifre esadecimali dello SHA-256 del programma.
Il target `hosting:main` ripete automaticamente il passaggio prima della
pubblicazione. Attendere la fine della build prima del deploy. Evitare
compilazioni simultanee nella stessa cartella di output. Se l’HTML contiene
un hash precedente, rigenerare la build Web da una cartella di output pulita.

## 3. Deploy

```bash
firebase deploy --only hosting:main
```

Questo comando pubblica in produzione. Verificare progetto e target prima di
eseguirlo.

## 4. Verifica live

Verificare subito il contenuto effettivo servito dal target `main`.

```bash
node scripts/check_web_release.mjs --live
```

Lo script confronta i byte della risposta con la build locale e verifica
`Cache-Control: no-cache` su `/`, `index.html`, `flutter_bootstrap.js` e
`version.json`. Per `main.dart.js?v=<hash>` verifica che la cache abbia
una durata positiva. Alla riapertura con cache valida controllare che il
browser riusi il programma.

Una copia scaricata con la vecchia scadenza può restare valida fino a un’ora.
Per la prova a freddo usare una sessione pulita. Su telefono da 390 px verificare
che il primo riquadro sia largo 358 px e alto 300 px sia prima sia dopo il primo
frame Flutter. Ripetere con la PWA già installata e tema scuro.

La parità statica dimostra il deploy dell'artefatto, non il funzionamento di
login, profilo o flussi autenticati. Per questi serve uno smoke separato con
un account reale.

_Ultima revisione: 2026-12-17._
