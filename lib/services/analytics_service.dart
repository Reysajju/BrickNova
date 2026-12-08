import 'package:bricknova_engine/bricknova_engine.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Analytics sink with graceful fallback. If Firebase cannot initialize
/// (offline, missing google-services.json / GoogleService-Info.plist, test
/// environment) events are dropped and the game runs normally - never
/// crashes (QA checklist).
class AnalyticsService implements TelemetrySink {
  FirebaseAnalytics? _analytics;
  final List<TelemetryEvent> _pending = [];

  AnalyticsService._();

  /// A disabled instance for tests and as an offline fallback.
  AnalyticsService.disabled() : _analytics = null;

  static Future<AnalyticsService> create() async {
    final s = AnalyticsService._();
    try {
      await Firebase.initializeApp();
      s._analytics = FirebaseAnalytics.instance;
    } catch (e) {
      // Missing config or offline: analytics disabled, gameplay continues.
      debugPrint('BrickNova: Firebase Analytics disabled ($e)');
    }
    return s;
  }

  @override
  void send(TelemetryEvent event) {
    if (_analytics == null) {
      if (_pending.length < 200) _pending.add(event);
      return;
    }
    try {
      _analytics!.logEvent(
        name: event.name,
        parameters: event.params
            .map((k, v) => MapEntry(k, v is num ? v : v.toString())),
      );
    } catch (_) {
      // Never let analytics crash gameplay.
    }
  }

  /// Called after a successful late init to flush queued events.
  void attach(FirebaseAnalytics analytics) {
    _analytics = analytics;
    final q = List<TelemetryEvent>.from(_pending);
    _pending.clear();
    for (final e in q) {
      send(e);
    }
  }
}
