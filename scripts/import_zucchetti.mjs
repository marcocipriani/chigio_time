// Import a Zucchetti attendance export (CSV, comma-separated, Italian dates
// D/M/YYYY) into users/{uid}/timesheets + users/{uid}/private/portale, and print
// an inconsistency report (CSV internal checks, CSV vs Firestore, CSV vs portal).
//
// DRY-RUN by default. --apply writes. --offline skips Firestore (CSV checks only).
//   SA_KEY=/path/key.json node scripts/import_zucchetti.mjs <email> <csv> [portale.json] [--apply]
//   node scripts/import_zucchetti.mjs - <csv> [portale.json] --offline
//
// Only MISSING days are created. Days already in the app are never overwritten,
// just reported: this CSV folds hourly leave and banca ore into "entrata" and
// marks any full-day absence as "ferie", so the app doc can hold more detail.
//
// Day rules mirror DailyTimesheet.recomputedFromSegments (ADR-0018): lunch
// forced by the 9h rule, net = elapsed - pause - leave - lunch,
// extra = net + leave + bancaOre - std. Future dates (> today) are skipped.

import { readFileSync } from 'node:fs';

const args = process.argv.slice(2);
const flags = new Set(args.filter((a) => a.startsWith('--')));
const [email, csvPath, portalePath] = args.filter((a) => !a.startsWith('--'));
const apply = flags.has('--apply');
const offline = flags.has('--offline');
if (!email || !csvPath) {
  console.error('Usage: node scripts/import_zucchetti.mjs <email> <csv> [portale.json] [--apply|--offline]');
  process.exit(1);
}

const STD = 456; // 7h36, PCM ruolo
const today = new Date().toISOString().slice(0, 10);

const toMins = (s) => {
  if (!s) return 0;
  const m = String(s).trim().match(/^(\d{1,2})[:.](\d{2})$/);
  return m ? +m[1] * 60 + +m[2] : NaN;
};
const hm = (mins) => `${mins < 0 ? '-' : ''}${Math.floor(Math.abs(mins) / 60)}:${String(Math.abs(mins) % 60).padStart(2, '0')}`;
const span = (a, b) => (a && b ? toMins(b) - toMins(a) : 0);
// Local wall-clock ISO without zone, same shape as Dart DateTime.toIso8601String().
const iso = (dateId, mins) => `${dateId}T${String(Math.floor(mins / 60)).padStart(2, '0')}:${String(mins % 60).padStart(2, '0')}:00.000`;

export function forcedLunch(effElapsed) {
  if (effElapsed >= 570) return 30;
  if (effElapsed >= 540) return effElapsed - 540;
  return 0;
}

// ── parse CSV ───────────────────────────────────────────────────────────────
const issues = [];
const warn = (d, msg) => issues.push(`${d}  ${msg}`);
const lines = readFileSync(csvPath, 'utf8').trim().split(/\r?\n/);
const head = lines.shift().split(',');
const col = (name, i = 0) => head.reduce((acc, h, j) => (h === name ? [...acc, j] : acc), [])[i];
const C = {
  date: col('data'), sw: col('smartworking'), ferie: col('ferie'), mal: col('malattia'),
  in: col('entrata'), minBp: col('minimo buono pasto'), uscita: col('uscita'), out: col('uscita effettiva'),
  mp: col('maggior presenza'), lunchA: col('inizio pranzo'), lunchB: col('fine pranzo'),
  pauseA: col('inizio pausa'), pauseB: col('fine pausa'), bo: col('recupero banca ore'),
  corr: col('correzioni'), perm: col('permesso'), sposta: col('spostamento sede'), bp: col('buono pasto'),
};

const days = [];
for (const line of lines) {
  const r = line.split(',');
  const [d, m, y] = r[C.date].split('/');
  const dateId = `${y}-${m.padStart(2, '0')}-${d.padStart(2, '0')}`;
  const T = (k) => (r[C[k]] ?? '').trim();
  const day = { dateId, bp: T('bp') === '1', zMp: toMins(T('mp')), corr: toMins(T('corr')) };

  if (dateId > today) { day.skip = 'futuro'; days.push(day); continue; }

  if (T('mal') === 'TRUE') {
    Object.assign(day, { workType: 'leave', in: 540, out: 540, absenceKind: 'sickness', absenceUnit: 'daily', absenceDays: 1, countsAsSicknessPeriod: true });
  } else if (T('ferie') === 'TRUE') {
    Object.assign(day, { workType: 'holiday', in: 540, out: 540 });
  } else if (T('sw') === 'TRUE') {
    Object.assign(day, { workType: 'remote', in: 540, out: 540 + STD, pause: 0, lunch: 0, net: STD, extra: 0 });
  } else if (!T('in')) {
    day.skip = dateId === today ? 'futuro' : 'giornata vuota (nessuna timbratura, né SW/ferie/malattia)';
  } else {
    for (const k of ['in', 'out', 'lunchA', 'lunchB', 'pauseA', 'pauseB', 'bo', 'perm', 'sposta']) {
      if (T(k) && Number.isNaN(toMins(T(k)))) warn(dateId, `orario non valido ${k}="${T(k)}"`);
      else if (/\./.test(T(k))) warn(dateId, `orario con punto ${k}="${T(k)}" (letto come ${T(k).replace('.', ':')})`);
    }
    const inM = toMins(T('in')), outM = toMins(T('out'));
    const pause = span(T('pauseA'), T('pauseB'));
    const leave = toMins(T('perm'));
    const bo = toMins(T('bo'));
    const effElapsed = outM - inM - pause - leave;
    const lunch = Math.max(span(T('lunchA'), T('lunchB')), forcedLunch(effElapsed));
    const net = effElapsed - lunch;
    Object.assign(day, {
      workType: 'presence', in: inM, out: outM, pause, leave, lunch, net, bo,
      extra: net + leave + bo - STD, sposta: toMins(T('sposta')),
      segments: [
        { type: 'work', start: iso(dateId, inM), end: iso(dateId, outM) },
        ...(pause ? [{ type: 'pause', start: iso(dateId, toMins(T('pauseA'))), end: iso(dateId, toMins(T('pauseB'))) }] : []),
        ...(T('lunchA') && T('lunchB') ? [{ type: 'lunch', start: iso(dateId, toMins(T('lunchA'))), end: iso(dateId, toMins(T('lunchB'))) }] : []),
        ...(leave ? [{ type: 'leave', mins: leave }] : []),
        ...(bo ? [{ type: 'banca_ore', mins: bo }] : []),
      ],
    });
    // CSV internal checks
    const expUscita = inM + STD + span(T('pauseA'), T('pauseB')) + Math.max(span(T('lunchA'), T('lunchB')), 0) - bo;
    if (Math.abs(expUscita - toMins(T('uscita'))) > 0 && !(span(T('lunchA'), T('lunchB')) < 30 && effElapsed >= 570)) {
      warn(dateId, `colonna "uscita" ${T('uscita')} ≠ attesa ${hm(expUscita)}`);
    }
    // Zucchetti "correzioni" = lunch forced by the 9h rule, already out of maggior presenza.
    if (day.extra > 0 && day.extra !== day.zMp) warn(dateId, `extra calcolato ${hm(day.extra)} ≠ maggior presenza Zucchetti ${hm(day.zMp)}`);
    if (day.corr && day.corr !== day.lunch - span(T('lunchA'), T('lunchB'))) warn(dateId, `correzioni ${T('corr')} ≠ pranzo forzato ${hm(day.lunch)}`);
    if (day.extra < 0) warn(dateId, `deficit ${hm(day.extra)} (uscita ${T('out')} prima del minimo, maggior presenza ${T('mp')})`);
    const bpDue = outM >= toMins(T('minBp'));
    if (bpDue !== day.bp) warn(dateId, `buono pasto ${day.bp ? '1' : '0'} ma uscita ${T('out')} ${bpDue ? '≥' : '<'} minimo BP ${T('minBp')}`);
  }
  if (day.skip && day.skip !== 'futuro') warn(dateId, day.skip);
  if (['holiday', 'leave'].includes(day.workType) && day.bp) warn(dateId, 'buono pasto su giornata di assenza');
  days.push(day);
}

// weekdays with no CSV row (excl. national holidays + Rome patron 29/6)
const FEST = ['01-01', '01-06', '04-25', '05-01', '06-02', '06-29', '08-15', '11-01', '12-08', '12-25', '12-26'];
const year = days[0].dateId.slice(0, 4);
const easterMon = { 2026: '04-06' }[year];
const have = new Set(days.map((d) => d.dateId));
for (let t = new Date(`${year}-01-01T12:00:00Z`); t.toISOString().slice(0, 10) <= today && t.getUTCFullYear() == year; t.setUTCDate(t.getUTCDate() + 1)) {
  const id = t.toISOString().slice(0, 10);
  const wd = t.getUTCDay();
  if (wd === 0 || wd === 6 || FEST.includes(id.slice(5)) || id.slice(5) === easterMon) continue;
  if (!have.has(id)) warn(id, 'giorno feriale assente dal CSV');
}

// ── portal cross-checks ─────────────────────────────────────────────────────
const portale = portalePath ? JSON.parse(readFileSync(portalePath, 'utf8')) : null;
const pastDays = days.filter((d) => !d.skip);
const month = today.slice(0, 7);
const inMonth = pastDays.filter((d) => d.dateId.startsWith(month));
const sum = (arr, f) => arr.reduce((a, d) => a + f(d), 0);
const summary = {
  presenza: pastDays.filter((d) => d.workType === 'presence').length,
  smart_working: pastDays.filter((d) => d.workType === 'remote').length,
  ferie_godute: pastDays.filter((d) => d.workType === 'holiday').length,
  ferie_pianificate: days.filter((d) => d.skip === 'futuro' && lines.find((l) => l.includes(`,${+d.dateId.slice(8)}/${+d.dateId.slice(5, 7)}/`))?.split(',')[C.ferie] === 'TRUE').length,
  buoni_mese: sum(inMonth, (d) => +d.bp),
  maggior_presenza_mese: sum(inMonth, (d) => d.zMp),
  banca_ore_usata_anno: sum(pastDays, (d) => d.bo || 0),
};
if (portale) {
  const tot = (summary.ferie_godute);
  const fs = portale.ferie_fruito_annuo + portale.fest_sopp_fruito_annuo;
  if (tot !== fs) issues.push(`PORTALE  ferie CSV godute ${tot} gg ≠ ferie fruito annuo ${portale.ferie_fruito_annuo} + fest. soppresse ${portale.fest_sopp_fruito_annuo} = ${fs}`);
  if (portale.ferie_residuo_anno_corrente + portale.ferie_residuo_anno_precedente !== portale.ferie_residue_totali)
    issues.push(`PORTALE  residuo AC ${portale.ferie_residuo_anno_corrente} + AP ${portale.ferie_residuo_anno_precedente} ≠ residue ${portale.ferie_residue_totali}`);
  if (portale.ferie_fruito_annuo > portale.ferie_spettanza && portale.ferie_residuo_anno_corrente === portale.ferie_spettanza)
    issues.push(`PORTALE  fruito annuo ${portale.ferie_fruito_annuo} > spettanza ${portale.ferie_spettanza} ma residuo AC = spettanza (${portale.ferie_residuo_anno_corrente}): contatori incoerenti`);
  const ferieMese = inMonth.filter((d) => d.workType === 'holiday').length;
  if (ferieMese !== portale.ferie_fruito_mese) issues.push(`PORTALE  ferie mese CSV ${ferieMese} ≠ portale ${portale.ferie_fruito_mese}`);
  if (summary.buoni_mese !== portale.buoni_pasto_mensili) issues.push(`PORTALE  buoni pasto mese CSV ${summary.buoni_mese} ≠ portale ${portale.buoni_pasto_mensili}`);
  if (summary.maggior_presenza_mese !== toMins(portale.maggior_presenza)) issues.push(`PORTALE  maggior presenza mese CSV ${hm(summary.maggior_presenza_mese)} ≠ portale ${portale.maggior_presenza}`);
  if (toMins(portale.totale_banca_ore_fruibile) !== toMins(portale.banca_ore_ac_residuo) + toMins(portale.banca_ore_ap_residuo))
    issues.push('PORTALE  totale banca ore ≠ AC + AP');
}

// ── Firestore diff / write ──────────────────────────────────────────────────
const toDoc = (d) => ({
  dateId: d.dateId,
  extraConvention: 2,
  startTime: iso(d.dateId, d.in),
  endTime: iso(d.dateId, d.out),
  standardPauseMins: d.pause ?? 0,
  leavePauseMins: d.leave ?? 0,
  lunchPauseMins: d.lunch ?? 0,
  netWorkedMins: d.net ?? 0,
  extraMins: d.extra ?? 0,
  sliMins: 0,
  sboMins: 0,
  workType: d.workType,
  segments: d.segments ?? [],
  ...(d.bo ? { bancaOreMins: d.bo } : {}),
  ...(d.sposta ? { note: `Spostamento sede ${hm(d.sposta)}` } : {}),
  ...(d.absenceKind ? { absenceKind: d.absenceKind, absenceUnit: d.absenceUnit, absenceDays: d.absenceDays, quotaYear: +year, countsAsSicknessPeriod: true } : {}),
  updatedAt: new Date().toISOString(),
});

let created = 0, different = 0, same = 0;
if (!offline) {
  const { db, uidForEmail } = await import('./lib_fs.mjs');
  const uid = await uidForEmail(email);
  const col = db.collection(`users/${uid}/timesheets`);
  const existing = new Map((await col.get()).docs.map((s) => [s.id, s.data()]));
  for (const id of existing.keys()) {
    if (id.startsWith(year) && id <= today && !pastDays.find((d) => d.dateId === id)) issues.push(`${id}  presente in app ma non in Zucchetti (${existing.get(id).workType})`);
  }
  // ponytail: one batch (500 writes max), a year has ~250 working days.
  const batch = db.batch();
  for (const d of pastDays) {
    const doc = toDoc(d);
    const old = existing.get(d.dateId);
    if (!old) {
      // create() fails the whole batch if the day appeared in the meantime.
      batch.create(col.doc(d.dateId), doc);
      created++;
      continue;
    }
    const keys = ['workType', ...(d.workType === 'presence' ? ['startTime', 'endTime', 'standardPauseMins', 'lunchPauseMins', 'netWorkedMins', 'extraMins'] : [])];
    const diff = keys.filter((k) => String(old[k] ?? '').slice(0, 16) !== String(doc[k]).slice(0, 16));
    if (!diff.length) { same++; continue; }
    const detail = [old.absenceKind, old.leavePauseMins && `permesso ${hm(old.leavePauseMins)}`, old.bancaOreMins && `banca ore ${hm(old.bancaOreMins)}`].filter(Boolean).join(', ');
    issues.push(`${d.dateId}  app≠Zucchetti (tengo app${detail ? `: ${detail}` : ''}): ${diff.map((k) => `${k} app=${String(old[k]).replace(/^.*T(\d\d:\d\d).*$/, '$1')} csv=${String(doc[k]).replace(/^.*T(\d\d:\d\d).*$/, '$1')}`).join(', ')}`);
    different++;
  }
  if (apply) {
    if (portale) {
      // Same shape as ProfileRepository.savePortaleData: private doc + drop legacy blob.
      const { FieldValue } = await import('firebase-admin/firestore');
      batch.set(db.doc(`users/${uid}/private/portale`), portale);
      batch.set(db.doc(`users/${uid}`), { portaleJson: FieldValue.delete(), updatedAt: FieldValue.serverTimestamp() }, { merge: true });
    }
    await batch.commit();
  }
}

console.log(`── ${apply ? 'APPLY' : offline ? 'OFFLINE' : 'DRY-RUN'} ─ giorni passati ${pastDays.length}, futuri saltati ${days.filter((d) => d.skip === 'futuro').length}, nuovi ${created}, diversi non toccati ${different}, uguali ${same}`);
console.log('── riepilogo', summary);
console.log(`── incongruenze (${issues.length})`);
issues.sort().forEach((i) => console.log('  ' + i));
process.exit(0);
