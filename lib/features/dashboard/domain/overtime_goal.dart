import 'dart:math' as math;

import '../../../core/utils/date_utils.dart';
import '../../timesheet/domain/daily_timesheet.dart';
import '../../timesheet/domain/monthly_balance.dart';

/// Traguardo del mese: i tetti che somma e i minuti che mancano a riempirli.
typedef OvertimeGoal = ({List<String> ids, int missing});

/// Tetti che l'utente vuole riempire. Un tetto escluso vale zero, cosi' la
/// maggior presenza passa al successivo. Se i filtri li escludono tutti (per
/// esempio dopo un cambio di inquadramento) valgono di nuovo tutti.
OvertimeCaps goalCaps(OvertimeCaps caps, Set<String> hidden) {
  final kept = (
    art9: hidden.contains('art9') ? 0 : caps.art9,
    sli: hidden.contains('sli') ? 0 : caps.sli,
    sbo: hidden.contains('sbo') ? 0 : caps.sbo,
  );
  return kept.art9 + kept.sli + kept.sbo > 0 ? kept : caps;
}

/// Un traguardo per tetto, cumulativi perche' si riempiono in ordine
/// (ADR-0020): l'ultimo li comprende tutti. Il debito del mese non ancora
/// compensato va recuperato prima di maturare altro.
List<OvertimeGoal> overtimeGoals(
  Iterable<DailyTimesheet> entries, {
  required OvertimeCaps caps,
  required String todayId,
}) {
  final month = monthlyOvertime(entries, caps: caps, todayId: todayId);
  final goals = <OvertimeGoal>[];
  var gap = 0;
  for (final (id, cap, filled) in [
    ('art9', caps.art9, month.split.art9),
    ('sli', caps.sli, month.split.sli),
    ('sbo', caps.sbo, month.split.sbo),
  ]) {
    if (cap <= 0) continue;
    gap += math.max(0, cap - filled);
    goals.add((
      ids: [...?goals.lastOrNull?.ids, id],
      missing: gap == 0 ? 0 : gap + month.uncovered,
    ));
  }
  return goals;
}

/// Giorni lavorativi ancora da fare in presenza fino a fine mese. Esclude
/// smart working, ferie e assenze registrate, comprese quelle solo richieste.
List<DateTime> presenceDaysLeft(
  Iterable<DailyTimesheet> entries, {
  required DateTime today,
  required bool includeToday,
}) {
  final away = {
    for (final e in entries)
      if (e.isRemote || e.isLeave || e.isHoliday) e.dateId,
  };
  return workingDaysBetween(
    DateTime(today.year, today.month, today.day + (includeToday ? 0 : 1)),
    DateTime(today.year, today.month + 1, 0),
  ).where((d) => !away.contains(dateIdOf(d))).toList();
}

/// Uscita che lascia [extraMins] di maggior presenza, con le stesse regole di
/// `DailyTimesheet.recomputedFromSegments`: il permesso copre l'orario dovuto
/// e oltre 9 ore nette il pranzo vale almeno 30 minuti.
DateTime exitForExtra(
  DateTime start, {
  required int stdMins,
  required int extraMins,
  int lunchMins = 0,
  int shortPauseMins = 0,
  int leaveMins = 0,
}) {
  final net = stdMins + extraMins - leaveMins;
  final lunch = net > 540 ? math.max(lunchMins, 30) : lunchMins;
  return start.add(Duration(minutes: net + leaveMins + shortPauseMins + lunch));
}

/// Entrata e pausa abituali, come mediane delle presenze del mese: servono a
/// stimare i giorni futuri.
// ponytail: a inizio mese, senza presenze, vale 09:00 con 30 minuti di pausa;
// leggere anche il mese prima se la stima dei primi giorni non basta.
({int startMins, int pauseMins}) typicalDay(
  Iterable<DailyTimesheet> entries, {
  required String todayId,
}) {
  final days = entries.where(
    (e) =>
        !e.isPlanned(todayId) &&
        !e.isRemote &&
        !e.isLeave &&
        !e.isHoliday &&
        e.netWorkedMins > 0,
  );
  int median(Iterable<int> values, int fallback) {
    final sorted = values.toList()..sort();
    return sorted.isEmpty ? fallback : sorted[sorted.length ~/ 2];
  }

  return (
    startMins: median(
      days.map((e) => e.startTime.hour * 60 + e.startTime.minute),
      540,
    ),
    pauseMins: median(
      days.map((e) => e.lunchPauseMins + e.standardPauseMins),
      30,
    ),
  );
}
