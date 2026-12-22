import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import '../../app/theme/app_motion.dart';
import '../../app/theme/color_schemes.dart';
import '../../core/constants/app_strings.dart';
import 'app_tappable.dart';

// Tab definitions ──────────────────────────────────────────────────────────

class _NavTab {
  final IconData icon;
  final String label;
  const _NavTab({required this.icon, required this.label});
}

const _tabs = [
  _NavTab(icon: Icons.home_rounded, label: AppStrings.navHome),
  _NavTab(icon: Icons.calendar_month_rounded, label: AppStrings.navTimesheet),
  _NavTab(icon: Icons.timer_rounded, label: AppStrings.navProjects),
  _NavTab(icon: Icons.group_rounded, label: AppStrings.navSocial),
  _NavTab(icon: Icons.payments_rounded, label: AppStrings.navSalary),
];

// Dimensions ───────────────────────────────────────────────────────────────

// Horizontal (mobile bottom pill)
// La larghezza si adatta ai telefoni stretti.
const double _kTabW = 64.0;
const double _kTabH = 48.0;

// Vertical (desktop side rail)
const double _kVTabW = 60.0;
const double _kVTabH = 64.0;

// FloatingNav ──────────────────────────────────────────────────────────────

class FloatingNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final bool isVertical;
  final bool inHeader;
  final bool? useBackdropFilter;

  /// Branch indices (into [_tabs]) to display, in order. Defaults to all
  /// tabs. The caller must ensure [currentIndex] is included, otherwise the
  /// sliding highlight has no valid position to animate to.
  final List<int>? visibleIndices;

  const FloatingNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.isVertical = false,
    this.inHeader = false,
    this.useBackdropFilter,
    this.visibleIndices,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final indices = visibleIndices ?? List.generate(_tabs.length, (i) => i);
    final position = indices.indexOf(currentIndex).toDouble();
    final count = indices.length;
    return Padding(
      padding: isVertical
          ? const EdgeInsets.symmetric(vertical: 24, horizontal: 8)
          : inHeader
          ? const EdgeInsets.only(top: 4)
          : EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              left: 12,
              right: 12,
            ),
      child: Center(
        heightFactor: 1,
        widthFactor: isVertical ? 1 : null,
        child: _GlassPill(
          isDark: isDark,
          useBackdropFilter:
              useBackdropFilter ?? (!kIsWeb || isVertical || inHeader),
          isVertical: isVertical,
          child: SizedBox(
            width: isVertical ? _kVTabW : _kTabW * count,
            height: isVertical
                ? _kVTabH * count
                : inHeader
                ? 44
                : _kTabH,
            child: Stack(
              fit: StackFit.expand,
              children: [
                FractionallySizedBox(
                  alignment: Alignment.topLeft,
                  widthFactor: isVertical ? 1 : 1 / count,
                  heightFactor: isVertical ? 1 / count : 1,
                  child: AnimatedSlide(
                    key: ValueKey(context.reduceMotion),
                    offset: isVertical
                        ? Offset(0, position)
                        : Offset(position, 0),
                    duration: context.motion(200),
                    curve: Curves.easeOutCubic,
                    child: _SlidingPill(isDark: isDark),
                  ),
                ),
                Flex(
                  direction: isVertical ? Axis.vertical : Axis.horizontal,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final i in indices)
                      Expanded(
                        child: _PressableTab(
                          tab: _tabs[i],
                          active: currentIndex == i,
                          isDark: isDark,
                          onTap: () => onTap(i),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// _GlassPill — 3D glass container with gradient border ─────────────────────

class _GlassPill extends StatelessWidget {
  final Widget child;
  final bool isDark;
  final bool useBackdropFilter;
  final bool isVertical;

  const _GlassPill({
    required this.child,
    required this.isDark,
    required this.useBackdropFilter,
    required this.isVertical,
  });

  @override
  Widget build(BuildContext context) {
    const radius = 40.0;
    const innerRadius = radius - 1.5;
    final surface = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? [
                  const Color(0xFF12142E).withValues(alpha: 0.82),
                  const Color(0xFF0A0C20).withValues(alpha: 0.78),
                ]
              : [
                  Colors.white.withValues(alpha: 0.75),
                  Colors.white.withValues(alpha: 0.55),
                ],
        ),
        borderRadius: BorderRadius.circular(innerRadius),
      ),
      child: child,
    );

    return Container(
      // 1.5 px gradient "border" via padding + gradient background
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: isDark ? 0.25 : 0.85),
            Colors.white.withValues(alpha: isDark ? 0.05 : 0.15),
          ],
        ),
        boxShadow: [
          // Drop shadow
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.50 : 0.13),
            blurRadius: isVertical ? 32 : 20,
            offset: Offset(0, isVertical ? 10 : 7),
            spreadRadius: -4,
          ),
          // Subtle upper rim highlight (3D glass edge)
          BoxShadow(
            color: Colors.white.withValues(alpha: isDark ? 0.06 : 0.45),
            blurRadius: 0,
            offset: const Offset(0, -1),
            spreadRadius: 0,
          ),
          // Inner bottom shadow for depth
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.05),
            blurRadius: 8,
            offset: const Offset(0, 3),
            spreadRadius: -2,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(innerRadius),
        child: useBackdropFilter
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: surface,
              )
            : surface,
      ),
    );
  }
}

// _SlidingPill — animated highlight behind active tab ──────────────────────

class _SlidingPill extends StatelessWidget {
  final bool isDark;

  const _SlidingPill({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  Colors.white.withValues(alpha: 0.18),
                  Colors.white.withValues(alpha: 0.10),
                ]
              : [
                  AppColors.blue600.withValues(alpha: 0.13),
                  AppColors.blue600.withValues(alpha: 0.07),
                ],
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.blue600.withValues(alpha: isDark ? 0.10 : 0.08),
            blurRadius: 10,
            spreadRadius: -2,
          ),
        ],
      ),
    );
  }
}

class _PressableTab extends StatelessWidget {
  final _NavTab tab;
  final bool active;
  final bool isDark;
  final VoidCallback onTap;

  const _PressableTab({
    required this.tab,
    required this.active,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active
        ? (isDark ? AppColors.blue200 : AppColors.blue800)
        : (isDark ? AppColors.neutral200 : AppColors.neutral700);
    return Semantics(
      selected: active,
      child: AppTappable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(tab.icon, size: 20, color: color),
            const SizedBox(height: 3),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  tab.label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
