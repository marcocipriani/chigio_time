import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/app_constants.dart';
import '../../app/theme/color_schemes.dart';
import '../../core/utils/haptics.dart';
import '../../core/constants/app_strings.dart';
import '../../features/profile/data/profile_repository.dart';
import 'floating_nav.dart';
import 'shell_shortcuts.dart';

// Chiavi delle viste della shell, in ordine di branch index — usate per
// nascondere/mostrare schede dal nav (vedi profilo → 'hiddenNavViews').
const _navViewKeys = ['home', 'timesheet', 'projects', 'social', 'salary'];

List<int> _visibleNavIndices(
  Map<String, dynamic>? profileData,
  int currentIndex,
) {
  final hidden =
      (profileData?['hiddenNavViews'] as List?)?.cast<String>() ?? const [];
  final visible = [
    for (var i = 0; i < _navViewKeys.length; i++)
      if (!hidden.contains(_navViewKeys[i])) i,
  ];
  // Garantisce che la scheda attiva sia sempre presente (es. deep link a una
  // vista nascosta), altrimenti l'highlight animato non avrebbe una posizione.
  if (!visible.contains(currentIndex)) {
    visible.add(currentIndex);
    visible.sort();
  }
  return visible;
}

class MainShellScreen extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;

  const MainShellScreen({super.key, required this.navigationShell});

  void _switchBranch(int i) {
    final reselected = i == navigationShell.currentIndex;
    if (!reselected) Haptics.selection();
    navigationShell.goBranch(i, initialLocation: reselected);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    SystemChrome.setSystemUIOverlayStyle(
      isDark
          ? const SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarBrightness: Brightness.dark,
              statusBarIconBrightness: Brightness.light,
            )
          : const SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarBrightness: Brightness.light,
              statusBarIconBrightness: Brightness.dark,
            ),
    );

    final isWide =
        MediaQuery.sizeOf(context).width >= AppConstants.desktopBreakpoint;
    final currentIndex = navigationShell.currentIndex;
    final nav = FloatingNav(
      inHeader: isWide,
      currentIndex: currentIndex,
      onTap: _switchBranch,
      visibleIndices: _visibleNavIndices(
        ref.watch(userProfileStreamProvider).value,
        currentIndex,
      ),
    );
    return ShellShortcuts(
      onSwitchBranch: _switchBranch,
      onShowHelp: () => _showShortcutsHelp(context),
      child: isWide
          ? _buildWide(context, isDark, nav)
          : _buildMobile(context, nav),
    );
  }

  void _showShortcutsHelp(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text(AppStrings.shortcutsTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            _ShortcutRow(keys: '1–5', label: 'Cambia scheda'),
            _ShortcutRow(keys: 'T', label: 'Vai al Cartellino'),
            _ShortcutRow(keys: 'O', label: 'Vai a Oggi / Home'),
            _ShortcutRow(keys: 'Esc', label: 'Torna alla Home'),
            _ShortcutRow(keys: '?', label: 'Mostra questo aiuto'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(AppStrings.close),
          ),
        ],
      ),
    );
  }

  // ── Mobile: full-width + bottom floating pill ─────────────────────────

  Widget _buildMobile(BuildContext context, Widget nav) {
    final media = MediaQuery.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      body: Stack(
        children: [
          Positioned.fill(
            child: MediaQuery(
              data: media.copyWith(
                padding: media.padding.copyWith(
                  bottom: media.padding.bottom + 88,
                ),
              ),
              child: navigationShell,
            ),
          ),
          Positioned(left: 0, right: 0, bottom: 0, child: nav),
        ],
      ),
    );
  }

  Widget _buildWide(BuildContext context, bool isDark, Widget nav) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          Positioned.fill(child: navigationShell),
          SafeArea(
            child: Align(alignment: Alignment.topCenter, child: nav),
          ),
          // F4 — pulsante "i" scorciatoie tastiera. In basso a sinistra per
          // non sovrapporsi all'avatar profilo (in alto a destra nel GlassHeader).
          Positioned(
            left: 12,
            bottom: 12,
            child: Material(
              color: Colors.transparent,
              child: IconButton(
                tooltip: AppStrings.shortcutsTitle,
                icon: Icon(
                  Icons.keyboard_rounded,
                  size: 20,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.6)
                      : AppColors.neutral600,
                ),
                onPressed: () => _showShortcutsHelp(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Keyboard shortcut help row (F4) ────────────────────────────────────────

class _ShortcutRow extends StatelessWidget {
  final String keys;
  final String label;
  const _ShortcutRow({required this.keys, required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.blue600.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              keys,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.blue600,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}
