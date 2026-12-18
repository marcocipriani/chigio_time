import 'package:chigio_time/features/profile/data/profile_repository.dart';
import 'package:chigio_time/shared/widgets/app_tappable.dart';
import 'package:chigio_time/shared/widgets/floating_nav.dart';
import 'package:chigio_time/shared/widgets/main_shell_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  for (final width in [320.0, 768.0, 1024.0]) {
    testWidgets('switches immediately and preserves scroll at width $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 700);
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: '/tab0',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) => MainShellScreen(navigationShell: shell),
            branches: [
              for (var i = 0; i < 5; i++)
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/tab$i',
                      builder: (_, _) => i == 0
                          ? ListView.builder(
                              itemExtent: 80,
                              itemCount: 40,
                              itemBuilder: (_, j) => Text('row $j'),
                            )
                          : Center(child: Text('page $i')),
                    ),
                  ],
                ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileStreamProvider.overrideWith((_) => Stream.value(null)),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      final nav = tester.widget<FloatingNav>(find.byType(FloatingNav));
      expect(nav.inHeader, width >= 800);
      final tabs = find.byType(AppTappable);
      expect(tabs, findsNWidgets(5));
      for (final element in tabs.evaluate()) {
        expect(element.size!.shortestSide, greaterThanOrEqualTo(44));
      }
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      double offset() => tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position
          .pixels;
      final before = offset();
      expect(before, greaterThan(0));

      await tester.tap(find.text('Progetti'));
      await tester.pump();
      expect(find.text('page 2'), findsOneWidget);
      await tester.tap(find.text('Social'));
      await tester.pump();
      expect(find.text('page 3'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.pump();
      expect(offset(), closeTo(before, 1));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
