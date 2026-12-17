import 'package:chigio_time/features/dashboard/domain/totalizzatori.dart';
import 'package:chigio_time/features/timesheet/data/csv_export_service.dart';
import 'package:chigio_time/features/timesheet/data/csv_import_service.dart';
import 'package:chigio_time/features/timesheet/domain/absence_kind.dart';
import 'package:chigio_time/features/timesheet/domain/daily_timesheet.dart';
import 'package:chigio_time/features/timesheet/domain/day_segment.dart';
import 'package:chigio_time/features/timesheet/domain/manual_day_entry.dart';
import 'package:chigio_time/features/timesheet/domain/monthly_balance.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regole lette sul portale presenze (ADR-0020 e ADR-0021).
const _today = '2026-12-17';

DailyTimesheet _day(
  String dateId, {
  int net = 456,
  int extra = 0,
  String workType = WorkType.presence,
  String? absenceKind,
  String? requestStatus,
  int sli = 0,
  int sbo = 0,
  bool splitSet = false,
}) => DailyTimesheet(
  dateId: dateId,
  startTime: DateTime.parse('$dateId 09:00:00'),
  endTime: DateTime.parse('$dateId 17:06:00'),
  standardPauseMins: 0,
  lunchPauseMins: 30,
  netWorkedMins: net,
  extraMins: extra,
  sliMins: sli,
  sboMins: sbo,
  overtimeSplitSet: splitSet,
  workType: workType,
  absenceKind: absenceKind,
  requestStatus: requestStatus,
);

DaySegment _seg(String type, String from, String to, {String? kind}) =>
    DaySegment(
      type: type,
      start: DateTime.parse('2026-02-10 $from:00'),
      end: DateTime.parse('2026-02-10 $to:00'),
      absenceKind: kind,
    );

DailyTimesheet _recomputed(List<DaySegment> segments) => _day(
  '2026-02-10',
).copyWith(segments: segments).recomputedFromSegments(stdMins: 456);

void main() {
  group('maggior presenza del mese', () {
    const caps = (art9: 480, sli: 60, sbo: 120);

    test('riempie Art. 9, liquidata, banca ore, poi eccedenza', () {
      final m = monthlyOvertime(
        [
          _day('2026-03-03', extra: 300),
          _day('2026-03-02', extra: 400),
          _day('2026-03-04', extra: 50),
        ],
        caps: caps,
        todayId: _today,
      );
      expect(m.total, 750);
      expect(m.split, (art9: 480, sli: 60, sbo: 120, ope: 90));
      expect(m.byDay['2026-03-03'], (art9: 80, sli: 60, sbo: 120, ope: 40));
    });

    test('un\'uscita anticipata scala la maggior presenza', () {
      final m = monthlyOvertime([
        _day('2026-03-02', extra: 100),
        _day('2026-03-03', extra: -30),
      ], todayId: _today);
      expect((m.total, m.uncovered), (70, 0));

      // Anche quando il debito viene prima.
      final before = monthlyOvertime([
        _day('2026-03-02', extra: -30),
        _day('2026-03-03', extra: 20),
      ], todayId: _today);
      expect((before.total, before.uncovered), (0, 10));
    });

    test('la ripartizione impostata vince sui tetti', () {
      final m = monthlyOvertime(
        [_day('2026-03-02', extra: 100, sbo: 70, splitSet: true)],
        caps: caps,
        todayId: _today,
      );
      expect(m.split, (art9: 30, sli: 0, sbo: 70, ope: 0));
    });

    test('ignora il vecchio sboMins non scelto dall\'utente', () {
      final m = monthlyOvertime(
        [_day('2026-03-02', extra: 100, sbo: 100)],
        caps: caps,
        todayId: _today,
      );
      expect(m.split.art9, 100);
    });

    test('le giornate pianificate non contano', () {
      final m = monthlyOvertime([
        _day('2026-12-18', extra: 100),
        _day('2026-12-10', extra: 10, requestStatus: RequestStatus.requested),
      ], todayId: _today);
      expect(m.total, 0);
    });
  });

  group('giornata', () {
    test('copertura dopo l\'ultima uscita non crea maggior presenza', () {
      final day = _recomputed([
        _seg(DaySegment.work, '09:00', '15:41'),
        _seg(
          DaySegment.leave,
          '15:41',
          '17:45',
          kind: AbsenceKind.specialistVisit,
        ),
      ]);
      expect(day.extraMins, 0);
    });

    test('copertura prima dell\'entrata la crea', () {
      final day = _recomputed([
        _seg(DaySegment.leave, '08:00', '10:00', kind: AbsenceKind.shortLeave),
        _seg(DaySegment.work, '10:00', '16:20'),
      ]);
      expect(day.extraMins, greaterThan(0));
    });

    test('l\'assemblea matura il buono pasto, la visita no', () {
      List<DaySegment> segments(String kind) => [
        _seg(DaySegment.work, '09:00', '14:04'),
        _seg(DaySegment.leave, '14:04', '17:21', kind: kind),
      ];
      final assembly = _recomputed(segments(AbsenceKind.assembly));
      expect(assembly.netWorkedMins, 304);
      expect(assembly.earnsMeal(380), isTrue);
      expect(
        _recomputed(segments(AbsenceKind.specialistVisit)).earnsMeal(380),
        isFalse,
      );
    });

    test('lo spostamento sede si conta senza cambiare il calcolo', () {
      final work = _seg(DaySegment.work, '09:00', '17:06');
      final plain = _recomputed([work]);
      final moved = _recomputed([
        work,
        _seg(DaySegment.transfer, '11:00', '11:25'),
      ]);
      expect((moved.transferCount, moved.transferMins), (1, 25));
      expect(
        (moved.netWorkedMins, moved.extraMins),
        (plain.netWorkedMins, plain.extraMins),
      );
    });
  });

  test('ore mancanti: festivi, ferie e assenze non sono dovuti', () {
    // 1-7 gennaio 2026: festivi 1 e 6, weekend 3-4; restano 2, 5, 7.
    final missing = monthlyDeficitBefore(
      [
        _day('2026-01-02', net: 0, workType: WorkType.holiday),
        _day('2026-01-05', net: 400),
      ],
      today: DateTime(2026, 1, 8),
      stdMinsFor: (_) => 456,
    );
    expect(missing, 56 + 456);
  });

  group('richieste', () {
    final ferie = [
      for (final d in ['22', '23', '24', '28', '29', '30', '31'])
        _day(
          '2026-12-$d',
          net: 0,
          workType: WorkType.holiday,
          requestStatus: RequestStatus.approved,
        ),
    ];

    test('i giorni lavorativi saltano weekend e festivi', () {
      expect(
        workingDaysBetween(
          DateTime(2026, 12, 22),
          DateTime(2026, 12, 31),
        ).map((d) => d.day),
        [22, 23, 24, 28, 29, 30, 31],
      );
    });

    test('ferie a cavallo di Natale sono un solo gruppo', () {
      final groups = groupPlanned(ferie);
      expect(groups, hasLength(1));
      expect(groups.single.days, 7);
    });

    test('contate per stato, solo dopo l\'aggiornamento del portale', () {
      final entries = [
        ...ferie,
        _day('2026-12-01', net: 0, workType: WorkType.holiday),
        _day(
          '2027-01-04',
          net: 0,
          workType: WorkType.holiday,
          requestStatus: RequestStatus.requested,
        ),
        _day(
          '2026-12-21',
          net: 0,
          workType: WorkType.holiday,
          absenceKind: AbsenceKind.suppressedHoliday,
          requestStatus: RequestStatus.approved,
        ),
      ];
      expect(ferieAfter(entries, _today), (approved: 7, requested: 1));
    });

    test('il form conserva stato e festivita\' soppressa', () {
      final entry = buildManualDayEntry(
        dateId: '2026-12-21',
        start: DateTime(2026, 12, 21, 9),
        end: DateTime(2026, 12, 21, 17),
        workType: WorkType.holiday,
        stdMins: 456,
        absenceKind: AbsenceKind.suppressedHoliday,
        requestStatus: RequestStatus.requested,
      ).entry!;
      expect(entry.isFerie, isFalse);
      expect(entry.isRequested, isTrue);
      expect(DailyTimesheet.fromMap(entry.toMap()).isRequested, isTrue);
    });
  });

  test('CSV: smart working, ripartizione e spostamenti non si perdono', () {
    final days = [
      DailyTimesheet.remoteDay(DateTime(2026, 2, 9), stdMins: 456),
      _recomputed([
        _seg(DaySegment.work, '09:00', '18:30'),
        _seg(DaySegment.transfer, '11:00', '11:25'),
      ]).copyWith(sliMins: 20, sboMins: 30, overtimeSplitSet: true),
    ];
    final result = CsvImportService.parse(
      CsvExportService.buildSimpleCsv(days),
    );
    expect(result.errors, isEmpty);
    final [remote, office] = result.entries;
    expect((remote.isRemote, remote.netWorkedMins), (true, 456));
    expect(office.extraMins, days[1].extraMins);
    expect((office.sliMins, office.sboMins), (20, 30));
    expect(office.overtimeSplitSet, isTrue);
    expect(office.transferMins, 25);
  });

  test('mese dello storico: periodo, poi aggiornamento, poi oggi', () {
    final now = DateTime(2026, 5, 4);
    expect(portaleMonthId({'periodo': 'Dicembre 2026'}, now: now), '2026-12');
    expect(
      portaleMonthId({'periodo': '2026', 'fetched_at': '17/11/2026'}, now: now),
      '2026-11',
    );
    expect(portaleMonthId({'fetched_at': '31/02/2026'}, now: now), '2026-05');
  });
}
