// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'timer_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(WorkTimer)
final workTimerProvider = WorkTimerProvider._();

final class WorkTimerProvider extends $NotifierProvider<WorkTimer, TimerState> {
  WorkTimerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workTimerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workTimerHash();

  @$internal
  @override
  WorkTimer create() => WorkTimer();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(TimerState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<TimerState>(value),
    );
  }
}

String _$workTimerHash() => r'a0eb3de2ec92e08594b48548ece450b2834c0ef3';

abstract class _$WorkTimer extends $Notifier<TimerState> {
  TimerState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<TimerState, TimerState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<TimerState, TimerState>,
              TimerState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
