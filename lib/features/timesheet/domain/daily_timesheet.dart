import '../../../core/constants/app_constants.dart';
import '../../../core/utils/date_utils.dart';
import 'absence_consumption.dart';
import 'absence_kind.dart';
import 'day_segment.dart';

// Work types saved in Firestore under the `workType` field.
// 'presence'  = normal in-office day (default / null → backwards-compat)
// 'remote'    = smart-working day (full standard hours, meal auto-earned)
// 'leave'     = permesso orario / giornata permesso
// 'holiday'   = ferie
class WorkType {
  static const presence = 'presence';
  static const remote = 'remote';
  static const leave = 'leave';
  static const holiday = 'holiday';
}

// Slot in cui il BOE (Banca Ore come Esonero) è posizionato nella giornata.
// 'pre_entry'  = ore accreditate prima della timbratura di entrata
// 'pause'      = riduzione di una pausa (pranzo o breve)
// 'post_exit'  = completamento orario dopo la timbratura di uscita
class BoeSlot {
  static const preEntry = 'pre_entry';
  static const pause = 'pause';
  static const postExit = 'post_exit';
}

// Stato di una richiesta registrata in app. Null = giornata consuntiva, o
// futura gia' acquisita: vale come approvata. Una richiesta respinta si elimina.
class RequestStatus {
  static const requested = 'requested';
  static const approved = 'approved';
}

class DailyTimesheet {
  final String dateId;
  final DateTime startTime;
  final DateTime endTime;

  /// Short coffee/break pauses (not Art. 9)
  final int standardPauseMins;

  /// Art. 9 — permessi brevi (tracked separately for the monthly cap)
  final int leavePauseMins;
  final int lunchPauseMins;
  final int netWorkedMins;
  final int extraMins;

  /// Straordinario liquidato in busta paga (SLI) — default 0, backwards-compat
  final int sliMins;

  /// Straordinario messo in banca ore (SBO) — default 0, backwards-compat
  final int sboMins;
  // null means 'presence' for documents saved before this field was added
  final String? workType;
  final String? note;

  /// Minuti di banca ore usati come esonero (BOE) in questa giornata.
  /// La deduzione avviene prima su AP (anno precedente) poi su AC (anno corrente).
  final int bancaOreMins;

  /// Slot BOE: BoeSlot.preEntry | BoeSlot.pause | BoeSlot.postExit | null
  final String? boeSlot;

  // --- Dettaglio assenza personale (vedi AbsenceKind / docs/ccnl) ---
  /// Causale specifica quando workType == leave/holiday (vedi AbsenceKind).
  final String? absenceKind;

  /// AbsenceUnit.hourly | daily | period | null
  final String? absenceUnit;

  /// Consumo stimato in minuti (unita' hourly).
  final int absenceMins;

  /// Consumo stimato in giorni, anche frazionabile (unita' daily).
  final double absenceDays;

  /// Range data ISO (YYYY-MM-DD) per assenze multi-giorno (unita' period).
  final String? periodStart;
  final String? periodEnd;

  /// Anno di competenza dei contatori personali (default: anno di dateId).
  final int? quotaYear;

  /// Flag personale: questa assenza conta nel periodo di comporto malattia.
  final bool countsAsSicknessPeriod;

  /// Nasconde la causale dettagliata in viste social/export rapidi.
  final bool sensitive;

  /// Nota privata dell'utente (non mostrata nelle viste social).
  final String? personalNote;

  /// Promemoria personale: documentazione presente/non presente.
  final bool hasDocumentation;

  /// Day slices (work intervals + hourly leaves). Empty for full-day
  /// leave/holiday and for legacy docs whose fields couldn't be derived.
  final List<DaySegment> segments;

  /// Stato della richiesta (vedi [RequestStatus]), null se non e' una richiesta.
  final String? requestStatus;

  /// True quando [sliMins]/[sboMins] sono stati decisi dall'utente o letti dal
  /// portale. False = ripartizione automatica (vedi `monthlyOvertime`): le
  /// versioni precedenti scrivevano tutto l'extra in [sboMins] senza chiedere.
  final bool overtimeSplitSet;

  DailyTimesheet({
    required this.dateId,
    required this.startTime,
    required this.endTime,
    required this.standardPauseMins,
    this.leavePauseMins = 0,
    required this.lunchPauseMins,
    required this.netWorkedMins,
    required this.extraMins,
    this.sliMins = 0,
    this.sboMins = 0,
    this.workType,
    this.note,
    this.bancaOreMins = 0,
    this.boeSlot,
    this.absenceKind,
    this.absenceUnit,
    this.absenceMins = 0,
    this.absenceDays = 0,
    this.periodStart,
    this.periodEnd,
    this.quotaYear,
    this.countsAsSicknessPeriod = false,
    this.sensitive = false,
    this.personalNote,
    this.hasDocumentation = false,
    this.segments = const [],
    this.requestStatus,
    this.overtimeSplitSet = false,
  });

  /// Giornata di smart working: orario dichiarato dalle 09:00, nessuna pausa
  /// forzata e nessun segmento. Forma unica per Home, form e import CSV.
  factory DailyTimesheet.remoteDay(
    DateTime day, {
    required int stdMins,
    String? note,
  }) {
    final start = DateTime(day.year, day.month, day.day, 9);
    return DailyTimesheet(
      dateId: dateIdOf(day),
      startTime: start,
      endTime: start.add(Duration(minutes: stdMins)),
      standardPauseMins: 0,
      lunchPauseMins: 0,
      netWorkedMins: stdMins,
      extraMins: 0,
      workType: WorkType.remote,
      note: note,
    );
  }

  bool get isRemote => workType == WorkType.remote;
  bool get isLeave => workType == WorkType.leave;
  bool get isHoliday => workType == WorkType.holiday;

  /// Ferie vere: le festivita' soppresse condividono il tipo ma hanno quota
  /// propria (4 giorni, L. 937/77).
  bool get isFerie => isHoliday && absenceKind != AbsenceKind.suppressedHoliday;

  bool get isRequested => requestStatus == RequestStatus.requested;

  /// Giornata non ancora consuntiva: futura, o richiesta mai approvata. Resta
  /// fuori da ore, buoni pasto e contatori.
  bool isPlanned(String todayId) =>
      isRequested || dateId.compareTo(todayId) > 0;

  /// Minuti che maturano il buono pasto: il lavorato piu' le causali che il
  /// portale equipara al lavoro.
  int get mealMins => segments
      .where(
        (s) =>
            s.type == DaySegment.leave &&
            AbsencePlafonds.countsForMeal(s.absenceKind),
      )
      .fold(netWorkedMins, (sum, s) => sum + s.durationMins);

  bool earnsMeal(int thresholdMins) => mealMins >= thresholdMins;

  Iterable<DaySegment> get _transfers =>
      segments.where((s) => s.type == DaySegment.transfer);
  int get transferCount => _transfers.length;
  int get transferMins => _transfers.fold(0, (sum, s) => sum + s.durationMins);

  DailyTimesheet copyWith({
    String? dateId,
    DateTime? startTime,
    DateTime? endTime,
    int? standardPauseMins,
    int? leavePauseMins,
    int? lunchPauseMins,
    int? netWorkedMins,
    int? extraMins,
    int? sliMins,
    int? sboMins,
    String? workType,
    String? note,
    int? bancaOreMins,
    String? boeSlot,
    String? absenceKind,
    String? absenceUnit,
    int? absenceMins,
    double? absenceDays,
    String? periodStart,
    String? periodEnd,
    int? quotaYear,
    bool? countsAsSicknessPeriod,
    bool? sensitive,
    String? personalNote,
    bool? hasDocumentation,
    List<DaySegment>? segments,
    String? requestStatus,
    bool? overtimeSplitSet,
  }) => DailyTimesheet(
    dateId: dateId ?? this.dateId,
    startTime: startTime ?? this.startTime,
    endTime: endTime ?? this.endTime,
    standardPauseMins: standardPauseMins ?? this.standardPauseMins,
    leavePauseMins: leavePauseMins ?? this.leavePauseMins,
    lunchPauseMins: lunchPauseMins ?? this.lunchPauseMins,
    netWorkedMins: netWorkedMins ?? this.netWorkedMins,
    extraMins: extraMins ?? this.extraMins,
    sliMins: sliMins ?? this.sliMins,
    sboMins: sboMins ?? this.sboMins,
    workType: workType ?? this.workType,
    note: note ?? this.note,
    bancaOreMins: bancaOreMins ?? this.bancaOreMins,
    boeSlot: boeSlot ?? this.boeSlot,
    absenceKind: absenceKind ?? this.absenceKind,
    absenceUnit: absenceUnit ?? this.absenceUnit,
    absenceMins: absenceMins ?? this.absenceMins,
    absenceDays: absenceDays ?? this.absenceDays,
    periodStart: periodStart ?? this.periodStart,
    periodEnd: periodEnd ?? this.periodEnd,
    quotaYear: quotaYear ?? this.quotaYear,
    countsAsSicknessPeriod:
        countsAsSicknessPeriod ?? this.countsAsSicknessPeriod,
    sensitive: sensitive ?? this.sensitive,
    personalNote: personalNote ?? this.personalNote,
    hasDocumentation: hasDocumentation ?? this.hasDocumentation,
    segments: segments ?? this.segments,
    requestStatus: requestStatus ?? this.requestStatus,
    overtimeSplitSet: overtimeSplitSet ?? this.overtimeSplitSet,
  );

  /// Recomputes day totals from [segments]. I segmenti `work` collassano
  /// nello span [prima entrata, ultima uscita]: il portale conta come
  /// lavorati i buchi non giustificati fra due timbrature. Vedi ADR-0018.
  DailyTimesheet recomputedFromSegments({required int stdMins}) {
    if (segments.isEmpty) return this;

    // Solo i work posizionati definiscono lo span: un `work` con i soli
    // minuti (import o editor) non ha uno start da cui partire e qui
    // lanciava. Vedi DaySegment.validationError, che lo rifiuta a monte.
    final workSegs = segments
        .where(
          (s) =>
              s.type == DaySegment.work &&
              s.start != null &&
              s.end != null &&
              s.durationMins > 0,
        )
        .toList();
    if (workSegs.isEmpty) return this;

    var spanStart = workSegs.first.start!;
    var spanEnd = workSegs.first.end!;
    for (final s in workSegs) {
      if (s.start!.isBefore(spanStart)) spanStart = s.start!;
      if (s.end!.isAfter(spanEnd)) spanEnd = s.end!;
    }
    final span = spanEnd.difference(spanStart).inMinutes;

    var declaredLunch = 0, shortPause = 0, leaveSum = 0, boeSum = 0;
    var unworkedInSpan = 0, coversInSpan = 0, tailCover = 0;
    for (final s in segments) {
      if (s.type == DaySegment.work) continue;
      final duration = s.durationMins;
      if (duration <= 0) continue;
      final inSpan = s.overlapMins(spanStart, spanEnd);
      if (DaySegment.coversDuty(s.type) &&
          s.absenceKind != AbsenceKind.externalService &&
          s.start != null &&
          s.end != null &&
          s.end!.isAfter(spanEnd)) {
        tailCover += duration - inSpan;
      }
      switch (s.type) {
        case DaySegment.lunch:
          declaredLunch += duration;
          unworkedInSpan += inSpan;
        case DaySegment.pause:
          shortPause += duration;
          unworkedInSpan += inSpan;
        case DaySegment.leave:
          leaveSum += duration;
          coversInSpan += inSpan;
        case DaySegment.bancaOre:
          boeSum += duration;
          coversInSpan += inSpan;
      }
    }

    // La pausa pranzo viene tolta una volta sola: qui la si riammette nello
    // span perche' forcedLunchMins decide poi quanta toglierne davvero.
    final effective = span - (unworkedInSpan - declaredLunch) - coversInSpan;
    final lunch = AppConstants.forcedLunchMins(
      effective,
      alreadyTakenMins: declaredLunch,
    );
    final net = (effective - lunch).clamp(0, 9999).toInt();

    // Una copertura dopo l'ultima uscita completa l'orario dovuto ma non
    // produce maggior presenza: oltre il dovuto non si e' lavorato. Prima
    // dell'entrata o dentro lo span invece si', come sul portale (ADR-0020).
    final balance = net + leaveSum + boeSum - stdMins;
    final extra = balance > 0
        ? (balance - tailCover).clamp(0, balance).toInt()
        : balance;

    return copyWith(
      startTime: spanStart,
      endTime: spanEnd,
      standardPauseMins: shortPause,
      leavePauseMins: leaveSum,
      lunchPauseMins: lunch,
      bancaOreMins: boeSum,
      netWorkedMins: net,
      extraMins: extra,
    );
  }

  /// Deficit non coperto. `extraMins` contiene gia' permessi ed esoneri,
  /// quindi sottrarre di nuovo `leavePauseMins` sarebbe doppio conteggio.
  static int uncoveredDeficitMins(DailyTimesheet e) =>
      e.extraMins >= 0 ? 0 : -e.extraMins;

  /// Convenzione con cui `extraMins` e' stato calcolato in questo documento.
  /// 1 (marcatore assente) = `netto + banca ore − dovuto`, scritta da tutte le
  /// versioni precedenti ad ADR-0018. 2 = include la copertura del permesso.
  /// E' un marcatore esplicito e non una deduzione dalla presenza di
  /// `segments`: l'app in produzione dal 10 luglio 2026 scrive i segmenti *e*
  /// la vecchia formula, quindi dedurla lasciava non convertita proprio la
  /// popolazione che conta, e riconvertiva a ogni lettura una presenza con
  /// `segments` vuota e `leavePauseMins > 0`.
  static const extraConvention = 2;

  Map<String, dynamic> toMap() => {
    'dateId': dateId,
    'extraConvention': extraConvention,
    'startTime': startTime.toIso8601String(),
    'endTime': endTime.toIso8601String(),
    'standardPauseMins': standardPauseMins,
    'leavePauseMins': leavePauseMins,
    'lunchPauseMins': lunchPauseMins,
    'netWorkedMins': netWorkedMins,
    'extraMins': extraMins,
    'sliMins': sliMins,
    'sboMins': sboMins,
    'workType': workType ?? WorkType.presence,
    if (note != null && note!.isNotEmpty) 'note': note,
    // Sempre presenti, anche null: le scritture usano merge, e una giornata
    // pianificata come permesso e poi lavorata terrebbe causale e consumo.
    'bancaOreMins': bancaOreMins,
    'boeSlot': boeSlot,
    'absenceKind': absenceKind,
    'absenceUnit': absenceUnit,
    'absenceMins': absenceMins,
    'absenceDays': absenceDays,
    'periodStart': periodStart,
    'periodEnd': periodEnd,
    'quotaYear': quotaYear,
    'countsAsSicknessPeriod': countsAsSicknessPeriod,
    'sensitive': sensitive,
    'hasDocumentation': hasDocumentation,
    'requestStatus': requestStatus,
    'overtimeSplitSet': overtimeSplitSet,
    if (personalNote != null && personalNote!.isNotEmpty)
      'personalNote': personalNote,
    // Sempre presente, anche vuota: le scritture usano merge, e omettere il
    // campo lascerebbe su Firestore i segmenti della versione precedente
    // della giornata (una presenza diventata ferie li terrebbe, e i contatori
    // privilegiano i segmenti).
    'segments': segments.map((s) => s.toMap()).toList(),
    'updatedAt': DateTime.now().toUtc().toIso8601String(),
  };

  // Tolerant parse: a single legacy/corrupt doc (missing or unparseable
  // start/end time) must not throw and kill the whole timesheet stream.
  // Falls back to the day's midnight (from dateId), then to the epoch — every
  // other field in fromMap is likewise null-safe.
  static DateTime _parseDt(Object? value, String dateId) {
    if (value is String) {
      final dt = DateTime.tryParse(value);
      if (dt != null) return dt;
    }
    return DateTime.tryParse(dateId) ?? DateTime.fromMillisecondsSinceEpoch(0);
  }

  factory DailyTimesheet.fromMap(Map<String, dynamic> map) {
    final dateId = map['dateId'] as String? ?? '';
    final startTime = _parseDt(map['startTime'], dateId);
    final endTime = _parseDt(map['endTime'], dateId);
    final workType = map['workType'] as String?;
    final leavePauseMins = (map['leavePauseMins'] as num?)?.toInt() ?? 0;
    var extraMins = (map['extraMins'] as num?)?.toInt() ?? 0;

    // Parse segments; legacy docs (no field) derive them lazily so the
    // whole app can assume segments exist for presence/remote days.
    // Tolerant: a non-list `segments` value degrades to the derive path.
    final rawSegments = map['segments'];
    var segments = rawSegments is List
        ? rawSegments
              .whereType<Map>()
              .map((m) => DaySegment.fromMap(Map<String, dynamic>.from(m)))
              .toList()
        : const <DaySegment>[];
    final isFullDayAbsence =
        workType == WorkType.leave || workType == WorkType.holiday;
    if (segments.isEmpty && !isFullDayAbsence && endTime.isAfter(startTime)) {
      final lunchMins = (map['lunchPauseMins'] as num?)?.toInt() ?? 0;
      final pauseMins = (map['standardPauseMins'] as num?)?.toInt() ?? 0;
      final boeMins = (map['bancaOreMins'] as num?)?.toInt() ?? 0;
      segments = [
        DaySegment(type: DaySegment.work, start: startTime, end: endTime),
        if (leavePauseMins > 0)
          DaySegment(type: DaySegment.leave, mins: leavePauseMins),
        if (lunchMins > 0) DaySegment(type: DaySegment.lunch, mins: lunchMins),
        if (pauseMins > 0) DaySegment(type: DaySegment.pause, mins: pauseMins),
        if (boeMins > 0) DaySegment(type: DaySegment.bancaOre, mins: boeMins),
      ];
    }

    // La causale di giornata scende sul segmento `leave` che non ne porta una.
    // Vale per i segmenti derivati qui sopra e per quelli gia' sul documento:
    // il timer scrive il segmento con la causale della pausa, che puo' essere
    // nulla, e senza questo passaggio la causale sparisce da export, reimport
    // e contatori (che privilegiano i segmenti).
    final dayKind = map['absenceKind'] as String?;
    if (dayKind != null) {
      segments = [
        for (final s in segments)
          if (s.type == DaySegment.leave && s.absenceKind == null)
            DaySegment(
              type: s.type,
              start: s.start,
              end: s.end,
              mins: s.mins,
              absenceKind: dayKind,
            )
          else
            s,
      ];
    }

    // Documento scritto prima di ADR-0018: `extraMins` non contiene la
    // copertura del permesso. La differenza fra le due formule e' esattamente
    // `leavePauseMins` e non richiede di conoscere l'orario dovuto, cosi' una
    // giornata mai ricalcolata da' lo stesso `uncoveredDeficitMins` di una
    // ricalcolata senza portare `stdMins` dentro `fromMap`. Il marcatore
    // rende la conversione una volta sola: dedurla dai campi non lo era.
    if (map['extraConvention'] == null) extraMins += leavePauseMins;

    return DailyTimesheet(
      dateId: dateId,
      startTime: startTime,
      endTime: endTime,
      standardPauseMins: (map['standardPauseMins'] as num?)?.toInt() ?? 0,
      leavePauseMins: leavePauseMins,
      lunchPauseMins: (map['lunchPauseMins'] as num?)?.toInt() ?? 0,
      netWorkedMins: (map['netWorkedMins'] as num?)?.toInt() ?? 0,
      extraMins: extraMins,
      sliMins: (map['sliMins'] as num?)?.toInt() ?? 0,
      sboMins: (map['sboMins'] as num?)?.toInt() ?? 0,
      workType: workType,
      note: map['note'] as String?,
      bancaOreMins: (map['bancaOreMins'] as num?)?.toInt() ?? 0,
      boeSlot: map['boeSlot'] as String?,
      absenceKind: map['absenceKind'] as String?,
      absenceUnit: map['absenceUnit'] as String?,
      absenceMins: (map['absenceMins'] as num?)?.toInt() ?? 0,
      absenceDays: (map['absenceDays'] as num?)?.toDouble() ?? 0,
      periodStart: map['periodStart'] as String?,
      periodEnd: map['periodEnd'] as String?,
      quotaYear: (map['quotaYear'] as num?)?.toInt(),
      countsAsSicknessPeriod: map['countsAsSicknessPeriod'] as bool? ?? false,
      sensitive: map['sensitive'] as bool? ?? false,
      personalNote: map['personalNote'] as String?,
      hasDocumentation: map['hasDocumentation'] as bool? ?? false,
      segments: segments,
      requestStatus: map['requestStatus'] as String?,
      overtimeSplitSet: map['overtimeSplitSet'] as bool? ?? false,
    );
  }
}
