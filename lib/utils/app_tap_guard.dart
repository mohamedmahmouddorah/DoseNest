import 'dart:async';

import 'package:flutter/material.dart';

/// Drops rapid repeated taps and keeps a tapped control locked while its
/// asynchronous action is running.
///
/// Stateful forms should still disable their submit button while saving; this
/// guard also covers navigation and other buttons that do not have a busy state.
class AppTapGuard {
  AppTapGuard._();

  static final Stopwatch _clock = Stopwatch()..start();
  static const Duration _minimumTapInterval = Duration(milliseconds: 250);

  static VoidCallback? protect(VoidCallback? action) {
    if (action == null) return null;
    final gate = _TapGate();
    return () => gate.run(action);
  }

  static ValueChanged<T>? protectValue<T>(ValueChanged<T>? action) {
    if (action == null) return null;
    final gate = _TapGate();
    return (value) => gate.run(action, <Object?>[value]);
  }
}

class _TapGate {
  bool _inFlight = false;
  Duration? _lastAcceptedTap;

  void run(Function action, [List<Object?> arguments = const <Object?>[]]) {
    final now = AppTapGuard._clock.elapsed;
    final previous = _lastAcceptedTap;
    if (_inFlight ||
        (previous != null &&
            now - previous < AppTapGuard._minimumTapInterval)) {
      return;
    }
    _lastAcceptedTap = now;  

    final dynamic result;
    try {
      result = Function.apply(action, arguments);
    } catch (error, stackTrace) {
      Zone.current.handleUncaughtError(error, stackTrace);
      return;
    }

    if (result is Future) {
      _inFlight = true;
      unawaited(
        result.then<void>(
          (_) => _inFlight = false,
          onError: (Object error, StackTrace stackTrace) {
            _inFlight = false;
            Zone.current.handleUncaughtError(error, stackTrace);
          },
        ),
      );
    }
  }
}
