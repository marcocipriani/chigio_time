import 'package:chigio_time/features/dashboard/domain/overtime_goal.dart';
import 'package:chigio_time/features/dashboard/widgets/overtime_goal_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final thu = DateTime(2026, 12, 17);
  final fri = DateTime(2026, 12, 18);
  const allGoals = <OvertimeGoal>[
    (ids: ['art9'], missing: 0),
    (ids: ['art9', 'sli'], missing: 60),
    (ids: ['art9', 'sli', 'sbo'], missing: 900),
  ];

  Future<void> pump(
    WidgetTester tester, {
    List<OvertimeGoal> goals = allGoals,
    Set<String> caps = const {'art9', 'sli', 'sbo'},
    List<DateTime>? days,
    int remoteLeft = 0,
    DateTime? today,
    void Function(String)? onToggle,
    VoidCallback? onDayLess,
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 1400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: OvertimeGoalView(
                caps: caps,
                goals: goals,
                days: days ?? [thu, fri],
                remoteLeft: remoteLeft,
                today: today,
                typical: (startMins: 540, pauseMins: 30),
                exitOn: (day, extra) => exitForExtra(
                  day.add(const Duration(hours: 9)),
                  stdMins: 456,
                  extraMins: extra,
                  lunchMins: 30,
                ),
                onToggle: onToggle ?? (_) {},
                onDayLess: onDayLess,
                onDayMore: null,
                onOpenProfile: () {},
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('media al giorno, completati e uscita di oggi', (tester) async {
    await pump(tester, today: thu);
    expect(find.text('2 giorni in presenza'), findsOneWidget);
    expect(find.text('Completato ✓'), findsOneWidget);
    expect(find.text('+30m al giorno'), findsOneWidget);
    expect(find.text('oggi esci alle 17:36'), findsOneWidget);
    expect(find.text('+7h 30m al giorno'), findsOneWidget);
    expect(find.text('oggi oltre le 21:00'), findsOneWidget);
    expect(
      tester.getTopRight(find.text('Completato ✓')).dx,
      tester.getTopRight(find.text('+7h 30m al giorno')).dx,
    );
  });

  testWidgets('smart working previsto concentra le ore sui giorni rimasti', (
    tester,
  ) async {
    await pump(tester, remoteLeft: 1);
    expect(find.text('1 giorno in presenza'), findsOneWidget);
    expect(find.text('+1h al giorno'), findsOneWidget);
    expect(find.textContaining('oggi esci'), findsNothing);
  });

  testWidgets('la previsione si apre e omette i traguardi completati', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Ven 18'), findsNothing);
    await tester.tap(find.text('Previsione per giorno'));
    await tester.pumpAndSettle();
    expect(find.text('Gio 17'), findsOneWidget);
    expect(find.text('Ven 18'), findsOneWidget);
    expect(find.text('17:36'), findsNWidgets(2));
    expect(find.text('—'), findsNWidgets(2));
    expect(find.text('+ SBO'), findsOneWidget);
  });

  testWidgets('filtri e giorni chiamano il salvataggio; l ultimo resta', (
    tester,
  ) async {
    final toggled = <String>[];
    var less = 0;
    await pump(tester, onToggle: toggled.add, onDayLess: () => less++);
    await tester.tap(find.text('SBO'));
    await tester.tap(find.byTooltip('Un giorno in presenza in meno'));
    expect(toggled, ['sbo']);
    expect(less, 1);

    await pump(
      tester,
      goals: const [
        (ids: ['art9'], missing: 60),
      ],
      onToggle: toggled.add,
    );
    await tester.tap(find.text('Art.9').first);
    expect(toggled, ['sbo']);
  });

  testWidgets('nessun giorno rimasto: niente media ne previsione', (
    tester,
  ) async {
    await pump(tester, days: const []);
    expect(find.text('Nessun giorno in presenza rimasto'), findsOneWidget);
    expect(find.textContaining('al giorno'), findsNothing);
    expect(find.text('Previsione per giorno'), findsNothing);
  });

  testWidgets('senza tetti invita a impostarli', (tester) async {
    await pump(tester, caps: const {}, goals: const []);
    expect(find.text('Profilo'), findsOneWidget);
  });

  testWidgets('regge 320 px con testo al 200%', (tester) async {
    await pump(tester, today: thu, remoteLeft: 1, textScale: 2);
    await tester.ensureVisible(find.text('Previsione per giorno'));
    await tester.tap(find.text('Previsione per giorno'));
    await tester.pumpAndSettle();
    expect(find.text('Ven 18'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
