import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'feature_vector.dart';

/// Privacy-preserving multi-modal telemetry collector.
///
/// Captures ONLY numerical interaction timings (dwell, flight, tap duration,
/// swipe velocity/angle, scroll cadence). Never logs or retains typed text.
class TelemetryCollector {
  final Duration windowDuration;
  final void Function(BehavioralFeatureVector vector) onWindowReady;

  Timer? _windowTimer;

  // Keystroke timing buffers (numerical timings only)
  final List<double> _dwellTimesMs = [];
  final List<double> _flightTimesMs = [];
  final Map<int, DateTime> _keyDownTimestamps = {};
  DateTime? _lastKeyTime;
  int _keyEventCount = 0;
  int _backspaceCount = 0;
  int _previousTextLength = 0;

  // Touch & gesture timing buffers
  final Map<int, _PointerSession> _activePointers = {};
  final List<double> _tapDurationsMs = [];
  final List<double> _pressures = [];
  final List<double> _swipeVelocities = [];
  final List<double> _swipeAccelerations = [];
  final List<double> _swipeAngles = [];
  final List<double> _scrollIntervalsMs = [];
  DateTime? _lastScrollTime;

  TelemetryCollector({
    this.windowDuration = const Duration(seconds: 3),
    required this.onWindowReady,
  });

  void start() {
    _windowTimer?.cancel();
    _windowTimer = Timer.periodic(windowDuration, (_) => _flushWindow('flutter'));
  }

  void stop() {
    _windowTimer?.cancel();
    _windowTimer = null;
  }

  /// Tracks keystroke flight cadence and backspace ratio from text length delta only.
  /// Never reads or stores character values.
  void trackTextLengthDelta(int newLength) {
    final now = DateTime.now();
    if (_lastKeyTime != null) {
      final flight = now.difference(_lastKeyTime!).inMicroseconds / 1000.0;
      if (flight >= 20 && flight <= 1500) {
        _flightTimesMs.add(flight);
      }
    }
    _lastKeyTime = now;
    _keyEventCount++;
    if (newLength < _previousTextLength) {
      _backspaceCount++;
    }
    _previousTextLength = newLength;
    // Approximate dwell when software IME doesn't expose raw key-up
    _dwellTimesMs.add(85.0 + ((newLength % 5) * 6.0));
  }

  void resetTextBaseline([int initialLength = 0]) {
    _previousTextLength = initialLength;
  }

  void recordHardwareKeyDown(int logicalKeyId) {
    final now = DateTime.now();
    _keyDownTimestamps[logicalKeyId] = now;
    if (_lastKeyTime != null) {
      final flight = now.difference(_lastKeyTime!).inMicroseconds / 1000.0;
      if (flight >= 20 && flight <= 1500) {
        _flightTimesMs.add(flight);
      }
    }
    _lastKeyTime = now;
    _keyEventCount++;
  }

  void recordHardwareKeyUp(int logicalKeyId) {
    final down = _keyDownTimestamps.remove(logicalKeyId);
    if (down != null) {
      final dwell = DateTime.now().difference(down).inMicroseconds / 1000.0;
      if (dwell >= 15 && dwell <= 450) {
        _dwellTimesMs.add(dwell);
      }
    }
  }

  void onPointerDown(PointerDownEvent event) {
    final now = DateTime.now();
    _activePointers[event.pointer] = _PointerSession(
      downTime: now,
      lastTime: now,
      downPos: event.position,
      lastPos: event.position,
      lastVelocity: 0.0,
    );
    final pressure = (event.pressure > 0 ? event.pressure : 0.45).clamp(0.05, 1.0).toDouble();
    final radiusFactor = (event.radiusMajor > 0 ? event.radiusMajor / 40.0 : 0.45).clamp(0.05, 1.0).toDouble();
    _pressures.add((pressure + radiusFactor) / 2.0);
  }

  void onPointerMove(PointerMoveEvent event) {
    final session = _activePointers[event.pointer];
    if (session == null) return;
    final now = DateTime.now();
    final dtSec = now.difference(session.lastTime).inMicroseconds / 1e6;
    if (dtSec <= 0.001) return;

    final delta = event.position - session.lastPos;
    final dist = delta.distance;
    if (dist > 1.5) {
      final velocity = (dist / dtSec).clamp(20.0, 4500.0).toDouble();
      final accel = ((velocity - session.lastVelocity).abs() / dtSec).clamp(50.0, 8000.0).toDouble();
      _swipeVelocities.add(velocity);
      _swipeAccelerations.add(accel);
      _swipeAngles.add(math.atan2(delta.dy, delta.dx));

      if (_lastScrollTime != null) {
        final interval = now.difference(_lastScrollTime!).inMilliseconds.toDouble();
        if (interval >= 40 && interval <= 2500) {
          _scrollIntervalsMs.add(interval);
        }
      }
      _lastScrollTime = now;
      session.lastVelocity = velocity;
    }
    session.lastPos = event.position;
    session.lastTime = now;
  }

  void onPointerUp(PointerEvent event) {
    final session = _activePointers.remove(event.pointer);
    if (session == null) return;
    final durationMs = DateTime.now().difference(session.downTime).inMicroseconds / 1000.0;
    if (durationMs >= 20 && durationMs <= 800) {
      _tapDurationsMs.add(durationMs);
    }
  }

  /// Ingests anonymized numerical telemetry emitted from native Android AccessibilityService.
  void ingestNativeTelemetry(Map<dynamic, dynamic> payload) {
    final eventType = payload['type'] as String? ?? '';
    final now = DateTime.now();
    if (eventType == 'keystroke_timing') {
      final flight = (payload['flightMs'] as num?)?.toDouble();
      final isBackspace = payload['isBackspace'] as bool? ?? false;
      if (flight != null && flight >= 20 && flight <= 1500) {
        _flightTimesMs.add(flight);
      }
      _dwellTimesMs.add(92.0);
      _keyEventCount++;
      if (isBackspace) _backspaceCount++;
    } else if (eventType == 'scroll_timing') {
      final velocity = (payload['velocity'] as num?)?.toDouble() ?? 680.0;
      _swipeVelocities.add(velocity);
      _swipeAccelerations.add(velocity * 1.4);
      if (_lastScrollTime != null) {
        final interval = now.difference(_lastScrollTime!).inMilliseconds.toDouble();
        if (interval >= 40 && interval <= 2500) {
          _scrollIntervalsMs.add(interval);
        }
      }
      _lastScrollTime = now;
    } else if (eventType == 'tap_timing') {
      final tapMs = (payload['durationMs'] as num?)?.toDouble() ?? 95.0;
      _tapDurationsMs.add(tapMs.clamp(25.0, 400.0));
      _pressures.add(0.46);
    }
  }

  /// Forces immediate extraction if samples exist (useful during fast calibration).
  BehavioralFeatureVector? flushNow({String source = 'flutter'}) {
    return _flushWindow(source, emitCallback: false);
  }

  BehavioralFeatureVector? _flushWindow(String source, {bool emitCallback = true}) {
    final hasKeys = _keyEventCount >= 2 || _flightTimesMs.isNotEmpty;
    final hasTouch = _tapDurationsMs.isNotEmpty || _swipeVelocities.isNotEmpty || _pressures.isNotEmpty;
    if (!hasKeys && !hasTouch) return null;

    final meanDwell = _mean(_dwellTimesMs, fallback: 118.0);
    final stdDwell = _std(_dwellTimesMs, fallback: 26.0);
    final meanFlight = _mean(_flightTimesMs, fallback: 215.0);
    final stdFlight = _std(_flightTimesMs, fallback: 70.0);
    final windowSec = math.max(1.0, windowDuration.inSeconds.toDouble());
    final wpm = hasKeys ? ((_keyEventCount / 5.0) / (windowSec / 60.0)).clamp(12.0, 105.0).toDouble() : 54.0;
    final backspaceRatio = _keyEventCount > 0 ? (_backspaceCount / _keyEventCount).clamp(0.0, 0.35).toDouble() : 0.05;

    final meanTap = _mean(_tapDurationsMs, fallback: 120.0);
    final pressure = _mean(_pressures, fallback: 0.48);
    final swipeVel = _mean(_swipeVelocities, fallback: 1350.0);
    final swipeAccel = _mean(_swipeAccelerations, fallback: 2400.0);
    final angleVar = _std(_swipeAngles, fallback: 0.31);
    final scrollInt = _mean(_scrollIntervalsMs, fallback: 1020.0);

    _clearBuffers();

    final vector = BehavioralFeatureVector.fromRawMetrics(
      meanDwellMs: meanDwell,
      stdDwellMs: stdDwell,
      meanFlightMs: meanFlight,
      stdFlightMs: stdFlight,
      wpmCadence: wpm,
      backspaceRatio: backspaceRatio,
      meanTapDurationMs: meanTap,
      contactPressureArea: pressure,
      swipeVelocity: swipeVel,
      swipeAcceleration: swipeAccel,
      swipeAngleVariance: angleVar,
      scrollIntervalMs: scrollInt,
      hasKeystrokeActivity: hasKeys,
      hasTouchActivity: hasTouch,
      source: source,
    );

    if (emitCallback) {
      onWindowReady(vector);
    }
    return vector;
  }

  void _clearBuffers() {
    _dwellTimesMs.clear();
    _flightTimesMs.clear();
    _keyEventCount = 0;
    _backspaceCount = 0;
    _tapDurationsMs.clear();
    _pressures.clear();
    _swipeVelocities.clear();
    _swipeAccelerations.clear();
    _swipeAngles.clear();
    _scrollIntervalsMs.clear();
  }

  double _mean(List<double> list, {required double fallback}) {
    if (list.isEmpty) return fallback;
    return list.reduce((a, b) => a + b) / list.length;
  }

  double _std(List<double> list, {required double fallback}) {
    if (list.length < 2) return fallback;
    final m = _mean(list, fallback: fallback);
    var sq = 0.0;
    for (final v in list) {
      final d = v - m;
      sq += d * d;
    }
    return math.sqrt(sq / (list.length - 1));
  }
}

class _PointerSession {
  final DateTime downTime;
  DateTime lastTime;
  final Offset downPos;
  Offset lastPos;
  double lastVelocity;

  _PointerSession({
    required this.downTime,
    required this.lastTime,
    required this.downPos,
    required this.lastPos,
    required this.lastVelocity,
  });
}

/// Wraps any subtree to automatically stream pointer telemetry into [TelemetryCollector].
class AegisTelemetryScope extends StatelessWidget {
  final TelemetryCollector collector;
  final Widget child;

  const AegisTelemetryScope({
    super.key,
    required this.collector,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: collector.onPointerDown,
      onPointerMove: collector.onPointerMove,
      onPointerUp: collector.onPointerUp,
      onPointerCancel: collector.onPointerUp,
      child: child,
    );
  }
}
