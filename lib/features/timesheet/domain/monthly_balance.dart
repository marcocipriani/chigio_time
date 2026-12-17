import 'dart:math' as math;

import '../../../core/services/italian_holidays.dart';
import '../../../core/utils/date_utils.dart';
import 'daily_timesheet.dart';

/// Tetti mensili, in minuti, nell'ordine in cui si riempiono.
typedef OvertimeCaps = ({int art9, int sli, int sbo});

/// Maggior presenza ripartita: Art. 9, liquidata, banca ore, eccedenza.
typedef OvertimeSplit = ({int art9, int sli, int sbo, int ope});

/// Saldo di un mese. [uncovered] e' il debito che la maggior presenza del
/// mese non ha compensato.
typedef MonthlyOvertime = ({
  int total,
  int uncovered,
  OvertimeSplit split,
  Map<String, OvertimeSplit> byDay,
});

/// Ripartisce la maggior presenza del mese come il portale (ADR-0020): si
/// riempie prima l'Art. 9, poi lo straordinario liquidabile, poi la banca ore,
/// in ordine di data. Un'uscita anticipata scala la maggior presenza del mese.
///
/// Una giornata con `overtimeSplitSet` porta la propria ripartizione; le altre
/// seguono i tetti. Le giornate pianificate restano fuori.
MonthlyOvertime monthlyOvertime(
  Iterable<DailyTimesheet> entries, {
  OvertimeCaps caps = (art9: 0, sli: 0, sbo: 0),
  required String todayId,
}) {
  final limits = [caps.art9, caps.sli, caps.sbo, 1 << 31];
  final filled = [0, 0, 0, 0];
  final byDay = <String, OvertimeSplit>{};
  var debt = 0;

  final days = entries.where((e) => !e.isPlanned(todayId)).toList()
    ..sort((a, b) => a.dateId.compareTo(b.dateId));
  for (final e in days) {
    if (e.extraMins < 0) {
      var owed = -e.extraMins;
      for (var i = 3; i >= 0; i--) {
        final taken = math.min(filled[i], owed);
        filled[i] -= taken;
        owed -= taken;
      }
      debt += owed;
      continue;
    }
    final paid = math.min(debt, e.extraMins);
    debt -= paid;
    var rest = e.extraMins - paid;
    if (rest == 0) continue;

    final day = [0, 0, 0, 0];
    if (e.overtimeSplitSet) {
      day[1] = math.min(e.sliMins, rest);
      day[2] = math.min(e.sboMins, rest - day[1]);
      day[0] = rest - day[1] - day[2];
    } else {
      for (var i = 0; i < 4; i++) {
        day[i] = math.min(rest, math.max(0, limits[i] - filled[i]));
        rest -= day[i];
      }
    }
    for (var i = 0; i < 4; i++) {
      filled[i] += day[i];
    }
    byDay[e.dateId] = (art9: day[0], sli: day[1], sbo: day[2], ope: day[3]);
  }

  return (
    total: filled.fold(0, (a, b) => a + b),
    uncovered: debt,
    split: (art9: filled[0], sli: filled[1], sbo: filled[2], ope: filled[3]),
    byDay: byDay,
  );
}

/// Minuti ancora da lavorare sui giorni lavorativi del mese prima di [today].
/// Festivi, ferie e assenze a giornata intera non sono dovuti.
int monthlyDeficitBefore(
  Iterable<DailyTimesheet> entries, {
  required DateTime today,
  required int Function(DateTime day) stdMinsFor,
}) {
  final byDate = {for (final e in entries) e.dateId: e};
  var missing = 0;
  for (var d = 1; d < today.day; d++) {
    final day = DateTime(today.year, today.month, d);
    final e = byDate[dateIdOf(day)];
    if (e != null && !e.isRequested && (e.isLeave || e.isHoliday)) continue;
    if (day.weekday < DateTime.saturday && !ItalianHolidays.isHoliday(day)) {
      missing += stdMinsFor(day);
    }
    if (e != null && !e.isRequested) {
      missing -= e.netWorkedMins + e.leavePauseMins + e.bancaOreMins;
    }
  }
  return math.max(0, missing);
}

/// Giorni lavorativi fra [from] e [to], estremi inclusi.
List<DateTime> workingDaysBetween(DateTime from, DateTime to) => [
  for (
    var d = DateTime(from.year, from.month, from.day);
    !d.isAfter(to);
    d = DateTime(d.year, d.month, d.day + 1)
  )
    if (d.weekday < DateTime.saturday && !ItalianHolidays.isHoliday(d)) d,
];

/// Richieste consecutive dello stesso tipo e stato, pronte da elencare.
typedef PlannedGroup = ({DailyTimesheet first, DailyTimesheet last, int days});

/// Raggruppa le giornate pianificate: 24 e 28 dicembre sono consecutive
/// perche' in mezzo non c'e' nessun giorno lavorativo.
List<PlannedGroup> groupPlanned(Iterable<DailyTimesheet> planned) {
  final sorted = planned.toList()..sort((a, b) => a.dateId.compareTo(b.dateId));
  final groups = <PlannedGroup>[];
  for (final e in sorted) {
    final g = groups.isEmpty ? null : groups.last;
    if (g != null &&
        g.last.workType == e.workType &&
        g.last.absenceKind == e.absenceKind &&
        g.last.isRequested == e.isRequested &&
        workingDaysBetween(
              DateTime.parse(g.last.dateId),
              DateTime.parse(e.dateId),
            ).length <=
            2) {
      groups.last = (first: g.first, last: e, days: g.days + 1);
    } else {
      groups.add((first: e, last: e, days: 1));
    }
  }
  return groups;
}

/// Ferie non ancora scalate dal residuo del portale: quelle dopo la data
/// dell'ultimo aggiornamento, divise per stato.
({int approved, int requested}) ferieAfter(
  Iterable<DailyTimesheet> entries,
  String snapshotDateId,
) {
  final after = entries.where(
    (e) =>
        e.isFerie && (e.isRequested || e.dateId.compareTo(snapshotDateId) > 0),
  );
  final requested = after.where((e) => e.isRequested).length;
  return (approved: after.length - requested, requested: requested);
}
