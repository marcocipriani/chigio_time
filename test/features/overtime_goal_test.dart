import 'package:chigio_time/features/dashboard/domain/overtime_goal.dart';
import 'package:chigio_time/features/dashboard/presentation/timer_provider.dart';
import 'package:chigio_time/features/timesheet/domain/daily_timesheet.dart';
import 'package:flutter_test/flutter_test.dart';

const _today = '2026-12-17';
const _caps = (art9: 480, sli: 600, sbo: 600);

DailyTimesheet _day(
  String dateId, {
  int extra = 0,
  String? workType,
  String? requestStatus,
  String start = '09:00',
  int pause = 30,
}) => DailyTimesheet(
  dateId: dateId,
  startTime: DateTime.parse('$dateId $start:00'),
  endTime: DateTime.parse('$dateId 18:00:00'),
  standardPauseMins: 0,
  lunchPauseMins: pause,
  netWorkedMins: 456,
  extraMins: extra,
  workType: workType,
  requestStatus: requestStatus,
);

void main() {
  group('traguardi', () {
    test('sono cumulativi e partono da quanto gia fatto', () {
      final goals = overtimeGoals(
        [_day('2026-12-01', extra: 300)],
        caps: _caps,
        todayId: _today,
      );
      expect(goals.map((g) => g.ids.join('+')), [
        'art9',
        'art9+sli',
        'art9+sli+sbo',
      ]);
      expect(goals.map((g) => g.missing), [180, 780, 1380]);
    });

    test('un tetto pieno non manca piu, gli altri proseguono', () {
      final goals = overtimeGoals(
        [_day('2026-12-01', extra: 500)],
        caps: _caps,
        todayId: _today,
      );
      expect(goals.map((g) => g.missing), [0, 580, 1180]);
    });

    test('il debito non compensato si aggiunge a ogni traguardo', () {
      final goals = overtimeGoals(
        [_day('2026-12-01', extra: -60)],
        caps: _caps,
        todayId: _today,
      );
      expect(goals.first.missing, 540);
    });

    test('un tetto escluso passa le ore al successivo', () {
      final goals = overtimeGoals(
        [_day('2026-12-01', extra: 500)],
        caps: goalCaps(_caps, {'sli'}),
        todayId: _today,
      );
      expect(goals.map((g) => g.ids.join('+')), ['art9', 'art9+sbo']);
      expect(goals.map((g) => g.missing), [0, 580]);
    });

    test('filtri che escludono ogni tetto valgono come nessun filtro', () {
      const caps = (art9: 480, sli: 0, sbo: 0);
      expect(goalCaps(caps, {'art9'}), caps);
    });
  });

  group('giorni in presenza rimasti', () {
    test('salta festivi, smart working e assenze anche solo richieste', () {
      final days = presenceDaysLeft(
        [
          _day('2026-12-18', workType: WorkType.remote),
          _day('2026-12-21', workType: WorkType.holiday),
          _day(
            '2026-12-22',
            workType: WorkType.leave,
            requestStatus: RequestStatus.requested,
          ),
        ],
        today: DateTime(2026, 12, 17, 10),
        includeToday: true,
      );
      expect(days.map((d) => d.day), [17, 23, 24, 28, 29, 30, 31]);
    });

    test('l ultimo giorno del mese, gia chiuso, non sconfina nel prossimo', () {
      expect(
        presenceDaysLeft(
          const [],
          today: DateTime(2026, 12, 31),
          includeToday: false,
        ),
        isEmpty,
      );
    });
  });

  test('uscita: la giornata salvata matura esattamente l extra chiesto', () {
    final start = DateTime(2026, 12, 17, 8, 52);
    for (final std in [372, 432, 456]) {
      for (final extra in [0, 18, 78, 84, 85, 138, 200]) {
        for (final (lunch, short, leave) in [
          (0, 0, 0),
          (30, 0, 0),
          (45, 10, 0),
          (0, 15, 60),
          (30, 0, 120),
        ]) {
          final exit = exitForExtra(
            start,
            stdMins: std,
            extraMins: extra,
            lunchMins: lunch,
            shortPauseMins: short,
            leaveMins: leave,
          );
          final saved = TimerState(
            startTime: start,
            currentTime: exit,
            standardWorkMins: std,
            totalLunchPauseMins: lunch,
            totalStandardPauseMins: short,
            totalLeavePauseMins: leave,
          ).buildEntry(endTime: exit);
          expect(
            saved.extraMins,
            extra,
            reason: 'std $std extra $extra pause $lunch/$short/$leave',
          );
        }
      }
    }
  });

  test('giornata tipica: mediana delle sole presenze consuntive', () {
    final typical = typicalDay([
      _day('2026-12-01', start: '08:30', pause: 30),
      _day('2026-12-02', start: '08:50', pause: 40),
      _day('2026-12-03', start: '11:00', pause: 60),
      _day('2026-12-04', workType: WorkType.remote, start: '07:00', pause: 0),
    ], todayId: _today);
    expect(typical, (startMins: 530, pauseMins: 40));
    expect(typicalDay(const [], todayId: _today), (
      startMins: 540,
      pauseMins: 30,
    ));
  });
}
