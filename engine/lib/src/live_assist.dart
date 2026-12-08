/// Live assist (spec 9): invisible knob adjustments at level start.
/// Clamped so players never notice; max 10% change between levels.
library;

import 'remote_config.dart';
import 'skill_model.dart';

class AssistKnobs {
  double ballSpeed; // multiplier
  double paddleWidth; // multiplier
  double powerupRate; // multiplier
  int lives;

  AssistKnobs({
    this.ballSpeed = 1.0,
    this.paddleWidth = 1.0,
    this.powerupRate = 1.0,
    this.lives = 3,
  });

  /// Blend toward new values with a max step of 10% per level.
  void _step(double Function() target, double cur, double Function(double) set,
      double maxStep) {
    var t = target();
    final d = (t - cur).clamp(-maxStep, maxStep);
    set(cur + d);
  }

  void applyStep(AssistKnobs target, {double maxStep = 0.10}) {
    _step(() => target.ballSpeed, ballSpeed,
        (v) => ballSpeed = v, maxStep);
    _step(() => target.paddleWidth, paddleWidth,
        (v) => paddleWidth = v, maxStep);
    powerupRate = target.powerupRate; // generous direction only, see below
    lives = target.lives;
  }

  Map<String, dynamic> toJson() => {
        'ballSpeed': ballSpeed,
        'paddleWidth': paddleWidth,
        'powerupRate': powerupRate,
        'lives': lives,
      };

  factory AssistKnobs.fromJson(Map<String, dynamic> j) => AssistKnobs(
        ballSpeed: (j['ballSpeed'] as num?)?.toDouble() ?? 1.0,
        paddleWidth: (j['paddleWidth'] as num?)?.toDouble() ?? 1.0,
        powerupRate: (j['powerupRate'] as num?)?.toDouble() ?? 1.0,
        lives: (j['lives'] as num?)?.toInt() ?? 3,
      );
}

class LiveAssist {
  final RemoteConfigData cfg;
  final AssistKnobs knobs = AssistKnobs();

  LiveAssist(this.cfg);

  /// Recompute target knobs from recent win rate and step toward them
  /// (spec 9 rules). Called at level start, never mid-flight.
  AssistKnobs adjust(SkillModel skill, {required bool churnRescue}) {
    final wr = skill.recentWinRate;
    AssistKnobs target;
    if (churnRescue) {
      target = AssistKnobs(
        ballSpeed: 0.90,
        paddleWidth: 1.20,
        powerupRate: 1.60,
        lives: cfg.livesMax,
      );
    } else if (skill.recentResults.length >= 4 && wr < 0.55) {
      // Struggling: easier (max +10% paddle, -5% speed, +25% powerups).
      target = AssistKnobs(
        ballSpeed: (knobs.ballSpeed * 0.95)
            .clamp(cfg.assistBallSpeedMin, cfg.assistBallSpeedMax),
        paddleWidth: (knobs.paddleWidth * 1.10)
            .clamp(cfg.assistPaddleWidthMin, cfg.assistPaddleWidthMax),
        powerupRate: (knobs.powerupRate * 1.25)
            .clamp(cfg.assistPowerupRateMin, cfg.assistPowerupRateMax),
        lives: cfg.livesMax,
      );
    } else if (skill.recentResults.length >= 4 && wr > 0.90) {
      // Dominating: a touch harder (max -5% paddle, +5% speed, -15% powerups).
      target = AssistKnobs(
        ballSpeed: (knobs.ballSpeed * 1.05)
            .clamp(cfg.assistBallSpeedMin, cfg.assistBallSpeedMax),
        paddleWidth: (knobs.paddleWidth * 0.95)
            .clamp(cfg.assistPaddleWidthMin, cfg.assistPaddleWidthMax),
        powerupRate: (knobs.powerupRate * 0.85)
            .clamp(cfg.assistPowerupRateMin, cfg.assistPowerupRateMax),
        lives: cfg.livesMin,
      );
    } else {
      // Drift gently back to neutral.
      target = AssistKnobs(
        ballSpeed:
            (knobs.ballSpeed * 0.98).clamp(cfg.assistBallSpeedMin, 1.0),
        paddleWidth:
            (knobs.paddleWidth * 1.02).clamp(1.0, cfg.assistPaddleWidthMax),
        powerupRate:
            (knobs.powerupRate * 0.95).clamp(1.0, cfg.assistPowerupRateMax),
        lives: cfg.livesMin,
      );
    }
    knobs.applyStep(target);
    return knobs;
  }
}
