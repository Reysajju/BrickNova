/// The brick grid: flat typed arrays, grid-lookup collision, no per-brick
/// objects. hp[i] == 0 means empty; special bricks carry a [BrickSpecial].
library;

import 'dart:typed_data';

import 'powerups.dart';
import 'constants.dart' show fieldW, hitDamage;

class BrickGrid {
  final int cols;
  final int rows;
  final Uint8List hp;
  final Uint8List hp0; // hp at level start (for regen + damage display)
  final Uint8List special;

  int totalHp = 0; // hp of all destructible bricks at start
  int brickCount = 0; // filled cells at start
  int _destroyedHp = 0; // hp removed so far (progress = destroyed / totalHp)
  int cellsCleared = 0;
  final List<int> _regenCells = [];

  BrickGrid(this.cols, this.rows)
      : hp = Uint8List(cols * rows),
        hp0 = Uint8List(cols * rows),
        special = Uint8List(cols * rows);

  int idx(int x, int y) => y * cols + x;

  bool inBounds(int x, int y) => x >= 0 && x < cols && y >= 0 && y < rows;

  bool filled(int x, int y) => inBounds(x, y) && hp[idx(x, y)] > 0;

  /// Called once after generation to finalize counters.
  void finalize() {
    totalHp = 0;
    brickCount = 0;
    _regenCells.clear();
    for (var i = 0; i < hp.length; i++) {
      if (hp[i] > 0) {
        totalHp += hp[i];
        brickCount++;
        if (special[i] == BrickSpecial.regen.index) _regenCells.add(i);
      }
    }
    _destroyedHp = 0;
    cellsCleared = 0;
  }

  double get clearFraction =>
      totalHp <= 0 ? 1.0 : (_destroyedHp / totalHp).clamp(0.0, 1.0);

  int get remainingHp => totalHp - _destroyedHp;

  bool get cleared => remainingHp <= 0;

  /// Apply 1 damage to a cell. Returns a [HitResult] describing what happened
  /// (caller spawns FX from it). Explosive cells chain via [chain] list.
  void damageCell(int x, int y, List<GridEvent> events, {bool silent = false}) {
    if (!inBounds(x, y)) return;
    final i = idx(x, y);
    if (hp[i] <= 0) return;
    hp[i]--;
    _destroyedHp++;
    if (silent) return;
    if (hp[i] == 0) {
      cellsCleared++;
      events.add(GridEvent.destroyed(x, y, special[i]));
      if (special[i] == BrickSpecial.explosive.index) {
        // Blast: fully clear every filled cell within the radius, then recount
        // progress from live cells (guarantees exact bookkeeping on chains).
        const r = 4;
        for (var dy = -r; dy <= r; dy++) {
          for (var dx = -r; dx <= r; dx++) {
            if (dx * dx + dy * dy > r * r) continue;
            final nx = x + dx, ny = y + dy;
            if (inBounds(nx, ny)) hp[idx(nx, ny)] = 0;
          }
        }
        _destroyedHp = totalHp - _countLiveHp();
        cellsCleared = _countCleared();
        events.add(GridEvent.explosion(x, y));
      }
    } else {
      events.add(GridEvent.chipped(x, y, hp[i]));
    }
  }

  /// Area damage used for the ball's hit radius: every filled cell within
  /// Chebyshev distance (hitRadius - 1) takes itDamage] damage.
  void damageArea(int cx, int cy, int hitRadius, List<GridEvent> events,
      {int damage = hitDamage}) {
    final r = hitRadius - 1;
    for (var dy = -r; dy <= r; dy++) {
      for (var dx = -r; dx <= r; dx++) {
        for (var d = 0; d < damage; d++) {
          damageCell(cx + dx, cy + dy, events);
        }
      }
    }
  }

  /// Regen bricks: restore 1 hp (up to start value) every [period] seconds.
  void tick(double dt, {double period = 3.0}) {
    if (_regenCells.isEmpty) return;
    _regenClock += dt;
    while (_regenClock >= period) {
      _regenClock -= period;
      for (final i in _regenCells) {
        if (hp[i] > 0 && hp[i] < hp0[i]) {
          hp[i]++;
          _destroyedHp--;
        }
      }
    }
  }

  double _regenClock = 0;

  /// Test/QA hook: pretend the level is [fraction] cleared.
  void setClearFractionForTest(double fraction) {
    _destroyedHp = (totalHp * fraction).round().clamp(0, totalHp);
  }

  /// Column (px space) of the nearest remaining brick to [fromX], or -1.
  /// Spiral search outward from fromX; used by the bot to aim.
  double nearestRemainingBrickX(double fromX) {
    final cx = (fromX / (fieldW / cols)).round().clamp(0, cols - 1);
    for (var d = 0; d < cols; d++) {
      for (final x in d == 0 ? [cx] : [cx - d, cx + d]) {
        if (x < 0 || x >= cols) continue;
        for (var y = rows - 1; y >= 0; y--) {
          if (hp[idx(x, y)] > 0) return (x + 0.5) * (fieldW / cols);
        }
      }
    }
    return -1;
  }

  /// Win sweep: remove any stragglers left above the clear threshold.
  void clearAllRemaining() {
    for (var i = 0; i < hp.length; i++) {
      hp[i] = 0;
    }
    _destroyedHp = totalHp;
  }

  int _countLiveHp() {
    var sum = 0;
    for (var i = 0; i < hp.length; i++) {
      sum += hp[i];
    }
    return sum;
  }

  int _countCleared() {
    var n = 0;
    for (var i = 0; i < hp.length; i++) {
      if (hp0[i] > 0 && hp[i] == 0) n++;
    }
    return n;
  }
}

/// Events the world converts into juice (particles, sounds, score).
class GridEvent {
  final int kind; // 0 = chipped, 1 = destroyed, 2 = explosion
  final int x;
  final int y;
  final int data; // remaining hp for chipped / special for destroyed

  GridEvent(this.kind, this.x, this.y, this.data);

  factory GridEvent.chipped(int x, int y, int hpLeft) =>
      GridEvent(0, x, y, hpLeft);
  factory GridEvent.destroyed(int x, int y, int special) =>
      GridEvent(1, x, y, special);
  factory GridEvent.explosion(int x, int y) => GridEvent(2, x, y, 0);
}
