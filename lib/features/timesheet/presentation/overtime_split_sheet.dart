import 'package:material_ui/material_ui.dart';

import '../../../app/theme/color_schemes.dart';
import '../../../core/constants/app_strings.dart';
import '../domain/daily_timesheet.dart';
import '../domain/monthly_balance.dart';

String _hm(int mins) =>
    '${mins ~/ 60}:${(mins % 60).toString().padLeft(2, '0')}';

/// Testo della ripartizione di un giorno o di un mese, solo voci non nulle.
String overtimeSplitLabel(OvertimeSplit s) => [
  if (s.art9 > 0) '${AppStrings.art9Label} ${_hm(s.art9)}',
  if (s.sli > 0) '${AppStrings.overtimePaid} ${_hm(s.sli)}',
  if (s.sbo > 0) '${AppStrings.overtimeBanked} ${_hm(s.sbo)}',
  if (s.ope > 0) '${AppStrings.overtimeOver} ${_hm(s.ope)}',
].join(' · ');

/// Corregge dove finisce la maggior presenza di una giornata. Restituisce la
/// giornata aggiornata, null se l'utente annulla.
Future<DailyTimesheet?> showOvertimeSplitDialog(
  BuildContext context, {
  required DailyTimesheet entry,
  required OvertimeSplit current,
}) {
  final extra = entry.extraMins;
  var paid = current.sli.clamp(0, extra);
  var banked = current.sbo.clamp(0, extra - paid);

  return showDialog<DailyTimesheet>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        Widget slider(
          String label,
          int value,
          int max,
          ValueChanged<int> set,
        ) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$label  ${_hm(value)}'),
            Slider(
              value: value.toDouble(),
              max: max.toDouble(),
              divisions: max == 0 ? null : max,
              label: _hm(value),
              onChanged: max == 0
                  ? null
                  : (v) => setState(() => set(v.round())),
            ),
          ],
        );

        return AlertDialog(
          title: const Text(AppStrings.overtimeSplitTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${AppStrings.art9Label}  ${_hm(extra - paid - banked)}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.orange600,
                ),
              ),
              const SizedBox(height: 12),
              slider(AppStrings.overtimePaid, paid, extra, (v) {
                paid = v;
                banked = banked.clamp(0, extra - paid);
              }),
              slider(
                AppStrings.overtimeBanked,
                banked,
                extra - paid,
                (v) => banked = v,
              ),
            ],
          ),
          actions: [
            if (entry.overtimeSplitSet)
              TextButton(
                onPressed: () => Navigator.pop(
                  ctx,
                  entry.copyWith(
                    sliMins: 0,
                    sboMins: 0,
                    overtimeSplitSet: false,
                  ),
                ),
                child: const Text(AppStrings.overtimeSplitAuto),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(AppStrings.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                ctx,
                entry.copyWith(
                  sliMins: paid,
                  sboMins: banked,
                  overtimeSplitSet: true,
                ),
              ),
              child: const Text(AppStrings.save),
            ),
          ],
        );
      },
    ),
  );
}
