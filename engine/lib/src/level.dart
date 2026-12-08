/// LevelSpec: everything needed to reproduce a level - seed + family + params.
/// The grid itself is always regenerated from the seed; nothing is stored.
library;

import 'families.dart';

class LevelSpec {
  final int seed;
  final FamilyId family;
  final double ballSpeed; // px/s
  final double paddleWidth; // fraction of field width
  final int hitRadius; // cells
  final double powerupRate; // multiplier
  final int paletteId; // 0..5 cosmetic palette rotation

  const LevelSpec({
    required this.seed,
    required this.family,
    required this.ballSpeed,
    required this.paddleWidth,
    required this.hitRadius,
    required this.powerupRate,
    this.paletteId = 0,
  });

  String displayName(int levelNumber) =>
      '${familySpec(family).label}-$levelNumber';

  Map<String, dynamic> toJson() => {
        'seed': seed,
        'family': family.name,
        'ballSpeed': ballSpeed,
        'paddleWidth': paddleWidth,
        'hitRadius': hitRadius,
        'powerupRate': powerupRate,
        'paletteId': paletteId,
      };

  factory LevelSpec.fromJson(Map<String, dynamic> j) => LevelSpec(
        seed: j['seed'] as int,
        family: FamilyId.values.byName(j['family'] as String),
        ballSpeed: (j['ballSpeed'] as num).toDouble(),
        paddleWidth: (j['paddleWidth'] as num).toDouble(),
        hitRadius: j['hitRadius'] as int,
        powerupRate: (j['powerupRate'] as num).toDouble(),
        paletteId: (j['paletteId'] ?? 0) as int,
      );
}

/// A fully generated, validated level: spec + live grid.
class Level {
  final LevelSpec spec;
  final dynamic grid; // BrickGrid (typed in brick_grid.dart; kept dynamic
  // only to avoid a circular import in this file - never accessed here).

  const Level(this.spec, this.grid);
}
