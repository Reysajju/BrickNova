/// Level families - parameter ranges that drive the generator.
/// Families are labels + ranges, never hand-authored levels.
library;

enum FamilyId { nova, qila, jazeera, bazaar, sahra }

class FamilySpec {
  final FamilyId id;
  final String label; // used in level names, e.g. "Nova-42"
  final double densityMin; // fraction of grid cells filled
  final double densityMax;
  final int hpMin;
  final int hpMax;
  final double ballSpeed; // px/s on the 540x960 logical field
  final double paddleWidth; // fraction of field width
  final int hitRadiusMin; // cells destroyed per ball hit
  final int hitRadiusMax;
  final double powerupRate; // multiplier on base drop rate
  final double steelRatio; // fraction of filled cells that are steel
  final double explosiveRatio; // fraction of filled cells that are explosive
  final double regenRatio; // rare, hard families only
  final String feel;

  const FamilySpec({
    required this.id,
    required this.label,
    required this.densityMin,
    required this.densityMax,
    required this.hpMin,
    required this.hpMax,
    required this.ballSpeed,
    required this.paddleWidth,
    required this.hitRadiusMin,
    required this.hitRadiusMax,
    required this.powerupRate,
    this.steelRatio = 0.0,
    this.explosiveRatio = 0.0,
    this.regenRatio = 0.0,
    required this.feel,
  });
}

const familySpecs = <FamilyId, FamilySpec>{
  // Dense neon core - fast ball, big clears, the signature family.
  FamilyId.nova: FamilySpec(
    id: FamilyId.nova,
    label: 'Nova',
    densityMin: 0.60,
    densityMax: 0.90,
    hpMin: 1,
    hpMax: 2,
    ballSpeed: 550,
    paddleWidth: 0.22,
    hitRadiusMin: 3,
    hitRadiusMax: 4,
    powerupRate: 1.0,
    explosiveRatio: 0.012,
    feel: 'Dense neon murals, fast ball, huge clears',
  ),
  // Fortress - shielded core, steel shell, boss feel.
  FamilyId.qila: FamilySpec(
    id: FamilyId.qila,
    label: 'Qila',
    densityMin: 0.45,
    densityMax: 0.65,
    hpMin: 2,
    hpMax: 4,
    ballSpeed: 640,
    paddleWidth: 0.16,
    hitRadiusMin: 3,
    hitRadiusMax: 4,
    powerupRate: 0.9,
    steelRatio: 0.06,
    explosiveRatio: 0.02,
    regenRatio: 0.003,
    feel: 'Shielded fortresses, steel shells, boss levels',
  ),
  // Islands - precision aiming between scattered blobs.
  FamilyId.jazeera: FamilySpec(
    id: FamilyId.jazeera,
    label: 'Jazeera',
    densityMin: 0.30,
    densityMax: 0.50,
    hpMin: 1,
    hpMax: 2,
    ballSpeed: 690,
    paddleWidth: 0.15,
    hitRadiusMin: 2,
    hitRadiusMax: 3,
    powerupRate: 1.1,
    feel: 'Scattered islands, precision aiming',
  ),
  // Stripes - rhythm and lanes.
  FamilyId.bazaar: FamilySpec(
    id: FamilyId.bazaar,
    label: 'Bazaar',
    densityMin: 0.40,
    densityMax: 0.60,
    hpMin: 1,
    hpMax: 3,
    ballSpeed: 510,
    paddleWidth: 0.22,
    hitRadiusMin: 3,
    hitRadiusMax: 3,
    powerupRate: 1.0,
    feel: 'Stripes and lanes, rhythmic clears',
  ),
  // Sahra (desert) - sparse relief levels, the easiest content in the game.
  FamilyId.sahra: FamilySpec(
    id: FamilyId.sahra,
    label: 'Sahra',
    densityMin: 0.15,
    densityMax: 0.35,
    hpMin: 1,
    hpMax: 1,
    ballSpeed: 430,
    paddleWidth: 0.28,
    hitRadiusMin: 4,
    hitRadiusMax: 4,
    powerupRate: 1.3,
    feel: 'Sparse dunes, easy relief',
  ),
};

FamilySpec familySpec(FamilyId id) => familySpecs[id]!;
