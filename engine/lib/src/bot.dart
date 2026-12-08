/// Headless bot player for calibration + QA (spec 7). Drives the real World
/// with a noisy paddle: reaction delay + aim error model player skill.
library;

import 'constants.dart';
import 'level.dart';
import 'level_validator.dart';
import 'world.dart';

class BotProfile {
  final String name;
  final double aimNoisePx; // gaussian aim error in px
  final double reactionS; // delay before correcting toward prediction
  final double sRef; // reference skill rating of this bot
  const BotProfile(this.name, this.aimNoisePx, this.reactionS, this.sRef);
}

// Tuned via the pool sim so win rates spread: weak ~20-35%, medium ~50%,
// strong ~85-95% across the pool (drives a healthy rating distribution).
const botWeak = BotProfile('weak', 40, 0.24, 800);
const botMedium = BotProfile('medium', 33, 0.17, 1000);
const botStrong = BotProfile('strong', 12, 0.07, 1200);

class BotRunResult {
  final bool win;
  final double durationS;
  final int livesLeft;
  final int paddleMisses;
  final int comboMax;
  const BotRunResult(
      this.win, this.durationS, this.livesLeft, this.paddleMisses, this.comboMax);
}

class BotPlayer {
  final BotProfile profile;
  late final World world;
  double _sinceCorrection = 999;
  double _targetX = fieldW / 2;

  BotPlayer(LevelSpec spec, this.profile, {int lives = 3}) {
    world = _buildWorld(spec, lives);
  }

  static World _buildWorld(LevelSpec spec, int lives) {
    final level = LevelValidator.generateValid(spec.family, spec.seed);
    return World(spec, level.grid, lives: lives);
  }

  /// Run to completion. [timeCapS] forces a loss (unwinnable level guard).
  /// [onTick] (optional) observes the world each frame - QA tooling only.
  BotRunResult run({double timeCapS = 240, double dt = fixedDt,
      void Function(World world, double t)? onTick}) {
    var t = 0.0;
    while (world.phase != GamePhase.win &&
        world.phase != GamePhase.lose &&
        t < timeCapS) {
      // Reaction: only correct toward a fresh prediction every reactionS.
      _sinceCorrection += dt;
      if (_sinceCorrection >= profile.reactionS) {
        _sinceCorrection = 0;
        final landing = world.predictLandingX();
        if (landing >= 0) {
          // Park under the ball with an offset that angles the return shot
          // toward the nearest remaining brick (what a real player does).
          // Weaker bots park closer to plain "under the ball".
          final aim = world.grid.nearestRemainingBrickX(landing);
          final halfW = world.paddleWidth / 2;
          var desiredOffset = 0.0;
          if (aim >= 0) {
            desiredOffset =
                ((aim - landing) * 0.12).clamp(-halfW * 0.7, halfW * 0.7);
          }
          // Skill noise: reaction delay already limits corrections; aim
          // error is gaussian scaled by the profile.
          final g = (world.spec.seed + t) * 0.001;
          final noise = profile.aimNoisePx * _gauss(g);
          _targetX = (landing - desiredOffset + noise).clamp(0.0, fieldW);
        } else {
          // Ball rising: drift to center (lazy human behavior).
          _targetX = _targetX * 0.98 + fieldW / 2 * 0.02;
        }
      }
      world.setPaddleTarget(_targetX);
      if (world.phase == GamePhase.serve ||
          world.balls.any((b) => b.held)) {
        world.launch();
      }
      world.update(dt);
      t += dt;
      onTick?.call(world, t);
    }
    final win = world.phase == GamePhase.win;
    return BotRunResult(
        win, t, world.lives, world.paddleMisses, world.comboMax);
  }

  static double _gauss(double x) =>
      // deterministic pseudo-gaussian in [-4, 4]
      ((x * 7919) % 1.0 - 0.5) * 6.0 + (((x * 104729) % 1.0) - 0.5) * 2.0;
}
