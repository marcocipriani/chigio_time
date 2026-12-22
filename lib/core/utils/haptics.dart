import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One touch can authorize at most one confirmation. Capture it before
/// awaiting a write, so later pointer or keyboard events cannot change its origin.
class Haptics extends StatefulWidget {
  const Haptics({super.key, required this.preferences, required this.child});

  final SharedPreferences preferences;
  final Widget child;
  static const preferenceKey = 'chigio_haptics';

  static bool enabled(SharedPreferences preferences) =>
      preferences.getBool(preferenceKey) ?? true;

  static VoidCallback confirmation(BuildContext context) {
    final scope = context.findAncestorStateOfType<_HapticsState>();
    if (scope == null ||
        !scope.touch ||
        HardwareKeyboard.instance.physicalKeysPressed.isNotEmpty) {
      return () {};
    }
    scope.touch = false;
    var pending = enabled(scope.widget.preferences);
    return () {
      if (!pending || !scope.mounted || !enabled(scope.widget.preferences)) {
        return;
      }
      pending = false;
      HapticFeedback.lightImpact().ignore();
    };
  }

  @override
  State<Haptics> createState() => _HapticsState();
}

class _HapticsState extends State<Haptics> {
  bool touch = false;

  bool _onKey(KeyEvent event) {
    touch = false;
    return false;
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (event) => touch = event.kind == PointerDeviceKind.touch,
    onPointerCancel: (_) => touch = false,
    child: widget.child,
  );
}
