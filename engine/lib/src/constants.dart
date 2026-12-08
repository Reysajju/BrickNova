/// Shared playfield constants - logical 540 x 960 portrait field, scaled to fit.
library;

const double fieldW = 540.0;
const double fieldH = 960.0;

/// Brick grid: 100 x 48 cells of 5.4 px - thousands of tiny "pixel" bricks,
/// tuned (via bot sim) so a strong player clears a level in 1-3 minutes.
const int gridCols = 100;
const int gridRows = 48;
const double cellSize = fieldW / gridCols; // 5.4
const double gridTop = 56.0; // below the HUD
const double gridBottom = gridTop + gridRows * cellSize; // 315.2

/// HP damage dealt to every cell in the ball's hit radius (blast).
const int hitDamage = 3;

const double paddleY = 872.0;
const double paddleHeight = 14.0;
const double ballRadius = 5.0;

const int maxBricks = 12000; // validator perf limit
const int steelHp = 8;

/// Ball physics: constant speed, no acceleration. Anti-stuck: if |vy| drops
/// below 20% of speed, force a minimum vertical component.
const double minVerticalFraction = 0.2;

/// Max bounce angle from vertical at paddle edges (degrees).
const double maxBounceAngleDeg = 60.0;

/// Fixed simulation timestep (60 Hz) used by the engine and the bot sim.
const double fixedDt = 1 / 60;

/// Hard floor: bounce budget while active.
const int hardFloorBounces = 3;

/// Mercy mechanic: on the last life with >= 85% cleared, the next destroyed
/// brick drops a helpful power-up. Once per level.
const double mercyClearThreshold = 0.85;

/// Win threshold: a level is won at 100% OR at this fraction (huge dense
/// levels; endgame-crawl protection). Remaining bricks sweep away on win.
const double clearThreshold = 0.96;

/// Interstitial ad policy (spec 11): only after a win, never before level 5,
/// at most one per [interstitialEveryN] levels, min [interstitialMinGapS] gap.
const int interstitialFirstLevel = 5;
const int interstitialEveryN = 4;
const int interstitialMinGapS = 90;
