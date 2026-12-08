/// Level difficulty rating L on an Elo-like scale (spec 5).
/// Raw feature score is calibrated against bot win probability.
library;

import 'constants.dart';
import 'level_generator.dart';

class LevelFeatures {
  final double totalHpNorm; // total hp / 3000
  final double density;
  final double ballSpeedNorm; // ballSpeed / 540
  final double paddleWidthNorm; // paddleWidth / 0.22
  final double steelRatio;
  final double gapComplexity; // 0..1 rough perimeter/area complexity
  final double powerupRateNorm; // powerupRate / 1.0
  final double hitRadiusNorm; // hitRadius / 2

  const LevelFeatures({
    required this.totalHpNorm,
    required this.density,
    required this.ballSpeedNorm,
    required this.paddleWidthNorm,
    required this.steelRatio,
    required this.gapComplexity,
    required this.powerupRateNorm,
    required this.hitRadiusNorm,
  });
}

LevelFeatures featuresOf(GeneratedLevel level) {
  final grid = level.grid;
  var steel = 0;
  var perimeter = 0;
  final filled = grid.brickCount;
  for (var y = 0; y < grid.rows; y++) {
    for (var x = 0; x < grid.cols; x++) {
      if (!grid.filled(x, y)) continue;
      if (grid.special[grid.idx(x, y)] == 2) steel++; // BrickSpecial.steel
      if (!grid.filled(x - 1, y) ||
          !grid.filled(x + 1, y) ||
          !grid.filled(x, y - 1) ||
          !grid.filled(x, y + 1)) {
        perimeter++;
      }
    }
  }
  return LevelFeatures(
    totalHpNorm: grid.totalHp / 3000,
    density: level.density,
    ballSpeedNorm: level.spec.ballSpeed / 540,
    paddleWidthNorm: level.spec.paddleWidth / 0.22,
    steelRatio: filled > 0 ? steel / filled : 0,
    gapComplexity: filled > 0 ? (perimeter / filled).clamp(0.0, 1.0) : 0,
    powerupRateNorm: level.spec.powerupRate,
    hitRadiusNorm: level.spec.hitRadius / 2,
  );
}

/// Raw difficulty score (spec 5.1 starting guess; bot calibration corrects).
double rawDifficulty(LevelFeatures f) {
  return 1.0 * f.totalHpNorm +
      0.8 * f.density +
      0.9 * f.ballSpeedNorm +
      0.6 * (1 - f.paddleWidthNorm) +
      1.2 * f.steelRatio +
      0.4 * f.gapComplexity -
      0.7 * f.powerupRateNorm -
      0.5 * f.hitRadiusNorm;
}

/// Convert a bot win probability at reference skill to a rating.
double ratingFromBotWinP(double pBot, double sRef) {
  final p = pBot.clamp(0.02, 0.98);
  return sRef - 400 * _log10(p / (1 - p));
}

/// Inverse: expected bot win probability for rating at reference skill.
double botWinPForRating(double l, double sRef) {
  final q = _pow10((l - sRef) / 400);
  return 1 / (1 + q);
}

double _log10(double v) {
  const ln10 = 2.302585092994046;
  var x = (v - 1) / (v + 1);
  final x2 = x * x;
  // ln(v) = 2 * atanh(x)
  var ln = 0.0;
  var k = 1.0;
  var term = x;
  for (var i = 0; i < 40; i++) {
    ln += term / k;
    term *= x2;
    k += 2;
  }
  return 2 * ln / ln10;
}

double _pow10(double v) {
  const e = 2.718281828459045;
  const ln10 = 2.302585092994046;
  final x = v * ln10;
  final i = x.floor();
  final f = x - i;
  final ef = 1 + f * (1 + f / 2 * (1 + f / 3 * (1 + f / 4 * (1 + f / 5))));
  var r = 1.0;
  var p = i.abs();
  var base = e;
  while (p > 0) {
    if (p & 1 == 1) r *= base;
    base *= base;
    p >>= 1;
  }
  return i >= 0 ? ef * r : ef / r;
}

// keep import used (constants referenced by callers of this library)
// ignore: unused_element
final _ = fieldW;
