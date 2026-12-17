import 'absence_kind.dart';
import 'daily_timesheet.dart';
import 'day_segment.dart';

/// Esito della costruzione manuale: la giornata da salvare, oppure il motivo
/// per cui non e' salvabile (stesso messaggio che mostra la timeline).
typedef ManualDayResult = ({DailyTimesheet? entry, String? error});

/// Costruisce la giornata dallo sheet di modifica manuale. Pura: nessun
/// repository e nessun Firestore, cosi' il salvataggio e' verificabile da un
/// test di comportamento invece che da un contratto sul sorgente.
///
/// I segmenti non-`work` della giornata sopravvivono: correggere l'orario di
/// uscita e' un'azione ordinaria, e sostituire l'intera lista cancellava in
/// silenzio permessi, pause ed esoneri della giornata. Il solo segmento di
/// lavoro viene riscritto dagli orari del form.
///
/// La giornata da cui conservarli si cerca per [dateId] fra [existingDays] —
/// le giornate del mese gia' caricate — e non la sceglie il chiamante: lo
/// sheet permette di cambiare giorno, e "Aggiungi giornata" lo apre senza
/// nessuna giornata su un giorno che puo' essere gia' timbrato. Prendere
/// quella con cui lo sheet e' stato aperto cancellava i segmenti del giorno
/// su cui si stava davvero salvando, e la validazione non se ne accorgeva:
/// una lista col solo `work` e' valida.
ManualDayResult buildManualDayEntry({
  required String dateId,
  required DateTime start,
  required DateTime end,
  required String workType,
  required int stdMins,
  Iterable<DailyTimesheet> existingDays = const [],
  String? absenceKind,
  String absenceUnit = AbsenceUnit.hourly,
  int absenceMins = 0,
  double absenceDays = 0,
  DateTime? periodStart,
  DateTime? periodEnd,
  bool sensitive = false,
  bool hasDocumentation = false,
  String personalNote = '',
  String? requestStatus,
}) {
  if (workType == WorkType.remote) {
    // Smart working: orario dichiarato, non un timbro reale — nessuna pausa
    // pranzo si applica e la giornata non ha segmenti.
    return (
      entry: DailyTimesheet.remoteDay(
        start,
        stdMins: stdMins,
      ).copyWith(requestStatus: requestStatus),
      error: null,
    );
  }

  final isPresence = workType == WorkType.presence;
  final isLeaveDetail = workType == WorkType.leave && absenceKind != null;
  // La festivita' soppressa e' una giornata di tipo ferie con quota propria.
  final isSuppressed =
      workType == WorkType.holiday &&
      absenceKind == AbsenceKind.suppressedHoliday;

  // I segmenti sono quelli della giornata di destinazione, non di quella da
  // cui lo sheet e' stato aperto: portano date assolute, e quelli del giorno
  // di partenza non si trascinano su un altro giorno.
  final onThisDay = existingDays.where((d) => d.dateId == dateId);
  final before = onThisDay.isEmpty ? null : onThisDay.first;
  final kept = before == null
      ? const <DaySegment>[]
      : before.segments.where((s) => s.type != DaySegment.work);
  final segments = isPresence
      ? [DaySegment(type: DaySegment.work, start: start, end: end), ...kept]
      : const <DaySegment>[];

  if (isPresence) {
    // Stessa regola dell'import e della timeline: quello che l'import
    // rifiuta l'editor non lo salva. Senza, i nuovi orari di lavoro
    // potrebbero non contenere piu' una pausa gia' registrata.
    final invalid = DaySegment.validationError(segments);
    if (invalid != null) return (entry: null, error: invalid);
  }

  final entry = DailyTimesheet(
    dateId: dateId,
    startTime: start,
    endTime: end,
    standardPauseMins: 0,
    lunchPauseMins: 0,
    netWorkedMins: 0,
    extraMins: 0,
    workType: workType,
    segments: segments,
    requestStatus: isPresence ? null : requestStatus,
    // Correggere un orario non tocca la ripartizione scelta a mano.
    sliMins: isPresence ? before?.sliMins ?? 0 : 0,
    sboMins: isPresence ? before?.sboMins ?? 0 : 0,
    overtimeSplitSet: isPresence && (before?.overtimeSplitSet ?? false),
    absenceKind: isLeaveDetail || isSuppressed ? absenceKind : null,
    absenceUnit: isLeaveDetail
        ? absenceUnit
        : (isSuppressed ? AbsenceUnit.daily : null),
    absenceMins: isLeaveDetail && absenceUnit == AbsenceUnit.hourly
        ? absenceMins
        : 0,
    absenceDays: isSuppressed
        ? 1
        : (isLeaveDetail && absenceUnit == AbsenceUnit.daily ? absenceDays : 0),
    periodStart: isLeaveDetail && absenceUnit == AbsenceUnit.period
        ? periodStart?.toIso8601String().split('T').first
        : null,
    periodEnd: isLeaveDetail && absenceUnit == AbsenceUnit.period
        ? periodEnd?.toIso8601String().split('T').first
        : null,
    quotaYear: isLeaveDetail ? start.year : null,
    countsAsSicknessPeriod:
        isLeaveDetail &&
        (absenceKind == AbsenceKind.sickness ||
            absenceKind == AbsenceKind.workInjury),
    sensitive: isLeaveDetail && sensitive,
    personalNote: isLeaveDetail && personalNote.isNotEmpty
        ? personalNote
        : null,
    hasDocumentation: isLeaveDetail && hasDocumentation,
  );

  return (
    entry: isPresence ? entry.recomputedFromSegments(stdMins: stdMins) : entry,
    error: null,
  );
}
