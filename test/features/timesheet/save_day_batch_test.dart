import 'package:chigio_time/features/timesheet/presentation/timesheet_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('saveDayBatch confirms once, only after a complete save', () async {
    var confirms = 0;
    void confirm() => confirms++;
    Future<void> ok(int _) async {}

    final full = await saveDayBatch(
      [1, 2, 3],
      skipped: 0,
      save: ok,
      confirm: confirm,
    );
    expect((full.saved, confirms), (3, 1));

    await saveDayBatch(<int>[], skipped: 0, save: ok, confirm: confirm);
    await saveDayBatch([1], skipped: 1, save: ok, confirm: confirm);
    expect(confirms, 1, reason: 'zero writes or skipped days: no confirmation');

    final failed = await saveDayBatch(
      [1, 2, 3, 4],
      skipped: 0,
      save: (n) async => n == 2 ? throw StateError('x') : null,
      confirm: confirm,
    );
    expect(
      (failed.saved, failed.failed, failed.remaining, confirms),
      (1, 1, 2, 1),
    );
  });
}
