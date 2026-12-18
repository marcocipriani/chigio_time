import 'package:chigio_time/features/dashboard/widgets/home_loading_skeleton.dart';
import 'package:chigio_time/shared/widgets/skeleton_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('matches the first Home viewport with one shared pulse', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: HomeLoadingSkeleton())),
    );

    expect(find.byKey(const Key('home-skeleton-hero')), findsOneWidget);
    expect(find.byKey(const Key('home-skeleton-intro')), findsOneWidget);
    expect(find.byKey(const Key('home-skeleton-card')), findsOneWidget);
    final pulse = find.descendant(
      of: find.byType(HomeLoadingSkeleton),
      matching: find.byType(FadeTransition),
    );
    expect(pulse, findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  for (final width in [320.0, 390.0, 799.0, 800.0, 1280.0]) {
    testWidgets('Home matches the Web loader at width $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 360);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(body: HomeLoadingSkeleton()),
        ),
      );
      final desktop = width >= 800;
      final column = desktop ? width / 2 - 24 : width - 32;
      expect(
        tester.getRect(find.byKey(const Key('home-skeleton-hero'))),
        Rect.fromLTWH(16, desktop ? 64 : 12, column, 300),
      );
      expect(
        tester.getRect(find.byKey(const Key('home-skeleton-card'))),
        Rect.fromLTWH(
          desktop ? width / 2 + 8 : 16,
          desktop ? 64 : 418,
          column,
          156,
        ),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('loading lists fit short screens without scrolling', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(height: 130, child: SkeletonList(count: 5)),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(SkeletonTile).first).height, 72);
  });

  testWidgets('reduced motion keeps the skeleton static', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(body: HomeLoadingSkeleton()),
        ),
      ),
    );
    final pulse = find.descendant(
      of: find.byType(HomeLoadingSkeleton),
      matching: find.byType(FadeTransition),
    );
    final fade = tester.widget<FadeTransition>(pulse);
    final before = fade.opacity.value;
    await tester.pump(const Duration(seconds: 2));
    expect(fade.opacity.value, before);
  });
}
