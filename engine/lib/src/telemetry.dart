/// Telemetry event model (spec 12). Pure data - the services layer decides
/// whether to send to Firebase, log, or no-op.
library;

class TelemetryEvent {
  final String name;
  final Map<String, Object?> params;
  const TelemetryEvent(this.name, this.params);

  static TelemetryEvent levelStart({
    required int levelNumber,
    required String family,
    required int seed,
    required double levelRating,
    required double skill,
    required double pExpected,
    required Map<String, dynamic> knobs,
  }) =>
      TelemetryEvent('level_start', {
        'level_number': levelNumber,
        'family': family,
        'seed': seed,
        'L': levelRating,
        'S': skill,
        'p_expected': pExpected,
        'knobs': knobs,
      });

  static TelemetryEvent levelEnd({
    required int levelNumber,
    required String result, // win | lose | quit
    required int livesLeft,
    required double clearFraction,
    required double durationS,
    required int paddleMisses,
    required int comboMax,
  }) =>
      TelemetryEvent('level_end', {
        'level_number': levelNumber,
        'result': result,
        'lives_left': livesLeft,
        'clear_fraction': clearFraction,
        'duration_s': durationS,
        'paddle_misses': paddleMisses,
        'combo_max': comboMax,
      });

  static TelemetryEvent churnRescue(String reason) =>
      TelemetryEvent('churn_rescue_triggered', {'reason': reason});

  static TelemetryEvent powerupCollected(String type) =>
      TelemetryEvent('powerup_collected', {'type': type});

  static TelemetryEvent adShown(String type, String placement) =>
      TelemetryEvent('ad_shown', {'type': type, 'placement': placement});

  static TelemetryEvent sessionStart() =>
      const TelemetryEvent('session_start', {});

  static TelemetryEvent sessionEnd(double lengthS) =>
      TelemetryEvent('session_end', {'length_s': lengthS});
}

/// Abstract sink the app implements (Firebase, debug console, no-op).
abstract class TelemetrySink {
  void send(TelemetryEvent event);
}
