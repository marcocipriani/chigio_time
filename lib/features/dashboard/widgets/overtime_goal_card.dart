import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_motion.dart';
import '../../../app/theme/color_schemes.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/chigio_quotes.dart';
import '../../../core/utils/date_utils.dart';
import '../../../shared/widgets/app_tappable.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/home_widget_header.dart';
import '../../profile/data/profile_repository.dart';
import '../../profile/domain/cap_period.dart';
import '../../timesheet/data/timesheet_repository.dart'
    show monthlyTimesheetsProvider;
import '../../timesheet/domain/daily_timesheet.dart';
import '../domain/overtime_goal.dart';
import '../presentation/timer_provider.dart';

const _labels = {
  'art9': AppStrings.art9Label,
  'sli': AppStrings.sliLabel,
  'sbo': AppStrings.sboLabel,
};

/// Widget Home "Obiettivo del mese": maggior presenza da fare ogni giorno per
/// riempire Art. 9, SLI e SBO entro fine mese.
class OvertimeGoalCard extends ConsumerWidget {
  const OvertimeGoalCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final today = todayId();
    final monthId = today.substring(0, 7);
    final profile = ref.watch(userProfileStreamProvider).asData?.value;
    final entries =
        ref
            .watch(
              monthlyTimesheetsProvider((year: now.year, month: now.month)),
            )
            .asData
            ?.value ??
        const <DailyTimesheet>[];
    final caps = overtimeCapsFor(
      ref.watch(capPeriodsStreamProvider).asData?.value ?? const [],
      profile,
      year: now.year,
      month: now.month,
    );
    // Lo snapshot cambia una volta al minuto, non a ogni tick del timer.
    final timer = ref.watch(workTimerProvider.select(TimerHeroSnapshot.new));
    final active = timer.state.isShiftActive;

    final hidden = {
      ...?(profile?['hiddenOvertimeGoals'] as List?)?.whereType<String>(),
    };

    // Oggi conta finche' il turno e' aperto o puo' ancora iniziare: dalle 21
    // il timer chiude la giornata da solo.
    final todayDone =
        timer.state.status == WorkState.completed ||
        now.hour >= 21 ||
        entries.any((e) => e.dateId == today && !e.isRequested);
    final days = presenceDaysLeft(
      entries,
      today: now,
      includeToday: active || !todayDone,
    );

    // Il profilo tiene i giorni di smart working previsti in tutto il mese:
    // registrarne uno lo scala da solo da quelli ancora da fare.
    final plan = profile?['overtimeGoalRemote'] as Map?;
    final planned = plan?['month'] == monthId
        ? (plan?['days'] as num?)?.toInt() ?? 0
        : 0;
    final registered = entries.where((e) => e.isRemote).length;
    final maxRemote = math.max(0, days.length - (active ? 1 : 0));
    final remoteLeft = (planned - registered).clamp(0, maxRemote);

    final typical = typicalDay(entries, todayId: today);
    int stdFor(DateTime day) => profile == null
        ? timer.state.standardWorkMins
        : AppConstants.stdMinsForDate(profile, day);

    DateTime exitOn(DateTime day, int extra) {
      final s = timer.state;
      if (!active || s.startTime == null || dateIdOf(day) != today) {
        return exitForExtra(
          day.add(Duration(minutes: typical.startMins)),
          stdMins: stdFor(day),
          extraMins: extra,
          lunchMins: typical.pauseMins,
        );
      }
      final ongoing = s.currentPauseStart == null
          ? 0
          : s.currentTime.difference(s.currentPauseStart!).inMinutes;
      int during(PauseType type, int mins) =>
          s.currentPauseType == type ? mins : 0;
      return exitForExtra(
        s.startTime!,
        stdMins: s.standardWorkMins,
        extraMins: extra,
        lunchMins:
            s.totalLunchPauseMins +
            during(PauseType.lunch, math.max(30, ongoing)),
        shortPauseMins:
            s.totalStandardPauseMins + during(PauseType.short, ongoing),
        leaveMins: s.totalLeavePauseMins + during(PauseType.leave, ongoing),
      );
    }

    Future<void> save(Map<String, dynamic> fields) =>
        ref.read(profileRepositoryProvider).updateProfileFields(fields);
    void saveRemote(int left) => save({
      'overtimeGoalRemote': {'month': monthId, 'days': registered + left},
    });

    return OvertimeGoalView(
      caps: {
        if (caps.art9 > 0) 'art9',
        if (caps.sli > 0) 'sli',
        if (caps.sbo > 0) 'sbo',
      },
      goals: overtimeGoals(
        entries,
        caps: goalCaps(caps, hidden),
        todayId: today,
      ),
      days: days,
      remoteLeft: remoteLeft,
      today: active ? DateTime(now.year, now.month, now.day) : null,
      typical: typical,
      exitOn: exitOn,
      onToggle: (id) => save({
        'hiddenOvertimeGoals':
            (hidden.contains(id) ? hidden.difference({id}) : {...hidden, id})
                .toList(),
      }),
      onDayLess: remoteLeft < maxRemote
          ? () => saveRemote(remoteLeft + 1)
          : null,
      onDayMore: remoteLeft > 0 ? () => saveRemote(remoteLeft - 1) : null,
      onOpenProfile: () => context.push('/profile'),
    );
  }
}

class OvertimeGoalView extends StatefulWidget {
  /// Tetti configurati, cioe' i filtri disponibili.
  final Set<String> caps;
  final List<OvertimeGoal> goals;

  /// Giorni candidati, compresi i [remoteLeft] che saranno in smart working.
  final List<DateTime> days;
  final int remoteLeft;

  /// Valorizzato solo a turno iniziato: mostra l'uscita di oggi.
  final DateTime? today;
  final ({int startMins, int pauseMins}) typical;
  final DateTime Function(DateTime day, int extraMins) exitOn;
  final void Function(String id) onToggle;
  final VoidCallback? onDayLess;
  final VoidCallback? onDayMore;
  final VoidCallback onOpenProfile;

  const OvertimeGoalView({
    super.key,
    required this.caps,
    required this.goals,
    required this.days,
    required this.remoteLeft,
    required this.today,
    required this.typical,
    required this.exitOn,
    required this.onToggle,
    required this.onDayLess,
    required this.onDayMore,
    required this.onOpenProfile,
  });

  @override
  State<OvertimeGoalView> createState() => _OvertimeGoalViewState();
}

class _OvertimeGoalViewState extends State<OvertimeGoalView> {
  bool _expanded = false;

  static String _p2(int n) => n.toString().padLeft(2, '0');

  static String _hm(int mins) {
    final h = mins ~/ 60, m = mins % 60;
    if (h == 0) return '${m}m';
    return m == 0 ? '${h}h' : '${h}h ${_p2(m)}m';
  }

  /// Orario, oppure null oltre le 21:00, quando il timer chiude il turno.
  static String? _time(DateTime day, DateTime exit) =>
      exit.isAfter(DateTime(day.year, day.month, day.day, 21))
      ? null
      : '${_p2(exit.hour)}:${_p2(exit.minute)}';

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textMain = isDark
        ? Colors.white.withValues(alpha: 0.92)
        : AppColors.neutral900;
    final textSub = isDark
        ? Colors.white.withValues(alpha: 0.6)
        : AppColors.neutral600;
    final accent = isDark ? AppColors.blue300 : AppColors.blue600;
    final success = isDark ? AppColors.green300 : AppColors.green600;

    final daysLeft = widget.days.length - widget.remoteLeft;
    int perDay(OvertimeGoal g) => (g.missing / daysLeft).ceil();
    final open = daysLeft == 0
        ? const <OvertimeGoal>[]
        : widget.goals.where((g) => g.missing > 0).toList();
    final shown = widget.goals.isEmpty
        ? const <String>[]
        : widget.goals.last.ids;

    Widget stepper(IconData icon, String label, VoidCallback? onTap) =>
        AppTappable(
          onTap: onTap,
          tooltip: label,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: onTap == null ? 0.05 : 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              size: 18,
              color: onTap == null ? textSub.withValues(alpha: 0.4) : accent,
            ),
          ),
        );

    Widget filter(String id) {
      final selected = shown.contains(id);
      // L'ultimo filtro attivo resta acceso: senza tetti non c'e' obiettivo.
      final locked = selected && shown.length == 1;
      return Semantics(
        selected: selected,
        child: AppTappable(
          onTap: locked ? null : () => widget.onToggle(id),
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: context.motion(140),
            constraints: const BoxConstraints(minHeight: 32),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.blue600
                  : (isDark ? Colors.white : Colors.black).withValues(
                      alpha: 0.07,
                    ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              _labels[id]!,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : textSub,
              ),
            ),
          ),
        ),
      );
    }

    Widget goalRow(OvertimeGoal g) {
      final done = g.missing == 0;
      final today = widget.today;
      final exit = done || today == null || !open.contains(g)
          ? null
          : _time(today, widget.exitOn(today, perDay(g)));
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: MergeSemantics(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g.ids.map((id) => _labels[id]).join(' + '),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: textMain,
                      ),
                    ),
                    if (!done)
                      Text(
                        AppStrings.goalMissing(_hm(g.missing)),
                        style: TextStyle(fontSize: 11, color: textSub),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (done || daysLeft > 0)
                      Text(
                        done
                            ? AppStrings.goalDone
                            : AppStrings.goalPerDay(_hm(perDay(g))),
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: done ? success : accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    if (!done && today != null && daysLeft > 0)
                      Text(
                        exit == null
                            ? AppStrings.goalExitTooLate
                            : AppStrings.goalExitToday(exit),
                        textAlign: TextAlign.end,
                        style: TextStyle(fontSize: 11, color: textSub),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget cell(String text, {bool strong = false}) => Expanded(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
          color: strong ? textMain : textSub,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );

    Widget forecast() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            cell(AppStrings.goalDayHeader, strong: true),
            for (final g in open)
              cell(
                '${g.ids.length > 1 ? '+ ' : ''}${_labels[g.ids.last]}',
                strong: true,
              ),
          ],
        ),
        const Divider(height: 12),
        for (final day in widget.days)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                cell(
                  '${AppStrings.weekdaysShort[day.weekday - 1]} ${day.day}',
                  strong: true,
                ),
                for (final g in open)
                  cell(_time(day, widget.exitOn(day, perDay(g))) ?? '—'),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Text(
          AppStrings.goalForecastNote(
            '${_p2(widget.typical.startMins ~/ 60)}:'
            '${_p2(widget.typical.startMins % 60)}',
            widget.typical.pauseMins,
          ),
          style: TextStyle(fontSize: 11, height: 1.35, color: textSub),
        ),
      ],
    );

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HomeWidgetHeader(
            pose: ChigioQuotes.calcolatrice,
            title: AppStrings.goalTitle,
            subtitle: widget.caps.isEmpty
                ? null
                : AppStrings.goalDaysLeft(daysLeft),
            trailing: widget.caps.isEmpty || widget.days.isEmpty
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      stepper(
                        Icons.remove_rounded,
                        AppStrings.goalDayLess,
                        widget.onDayLess,
                      ),
                      const SizedBox(width: 6),
                      stepper(
                        Icons.add_rounded,
                        AppStrings.goalDayMore,
                        widget.onDayMore,
                      ),
                    ],
                  ),
          ),
          if (widget.caps.isEmpty)
            HomeWidgetEmpty(
              message: AppStrings.goalNoCaps,
              ctaLabel: AppStrings.goalNoCapsCta,
              onCta: widget.onOpenProfile,
            )
          else ...[
            if (widget.remoteLeft > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  AppStrings.goalRemoteNote(widget.remoteLeft),
                  style: TextStyle(fontSize: 11, color: textSub),
                ),
              ),
            if (widget.caps.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [for (final id in widget.caps) filter(id)],
                ),
              ),
            for (final g in widget.goals) goalRow(g),
            if (open.isNotEmpty) ...[
              const SizedBox(height: 8),
              Semantics(
                expanded: _expanded,
                child: AppTappable(
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            AppStrings.goalForecast,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                        ),
                        Icon(
                          _expanded
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 20,
                          color: accent,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              AnimatedSize(
                duration: context.motion(180),
                alignment: Alignment.topCenter,
                child: _expanded ? forecast() : const SizedBox.shrink(),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
