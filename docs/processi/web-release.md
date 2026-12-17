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
node scripts/check_web_release.mjs
```

Il controllo confronta la versione con `pubspec.yaml`, verifica che la pagina
generata includa il bootstrap locale e riconosce il vecchio skeleton separato
nel JavaScript. Il target `hosting:main` lo ripete automaticamente prima
della pubblicazione. Attendere la fine della build prima del deploy. Evitare
compilazioni simultanee nella stessa cartella di output.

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
`Cache-Control: no-cache` su `/`, `index.html`, `flutter_bootstrap.js`, `main.dart.js` e
`version.json`.

Una copia scaricata con la vecchia scadenza può restare valida fino a un’ora.
Per la prova a freddo usare una sessione pulita. Su telefono da 390 px verificare
che il primo riquadro sia largo 358 px e alto 300 px sia prima sia dopo il primo
frame Flutter. Ripetere con la PWA già installata e tema scuro.

La parità statica dimostra il deploy dell'artefatto, non il funzionamento di
login, profilo o flussi autenticati. Per questi serve uno smoke separato con
un account reale.

_Ultima revisione: 2026-12-17._
