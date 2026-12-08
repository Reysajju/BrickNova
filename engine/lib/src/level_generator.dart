/// Automatic level generation - Pipeline B (procedural patterns) plus
/// Pipeline A (procedural art quantized to a palette, then mapped to HP).
/// Every level is a pure function of (family, seed). No hand-authored levels.
library;

import 'brick_grid.dart';
import 'constants.dart';
import 'families.dart';
import 'level.dart';
import 'powerups.dart';
import 'rng.dart';

class GeneratedLevel {
  final LevelSpec spec;
  final BrickGrid grid;
  final String patternName;
  final double density;
  final int totalHp;

  const GeneratedLevel(
      this.spec, this.grid, this.patternName, this.density, this.totalHp);

  FamilyId get family => spec.family;
}

class LevelGenerator {
  /// Pattern recipes available to the generator, keyed by family fit.
  static const List<String> patterns = [
    'mural', // pipeline A: procedural art quantized to a palette
    'blobs', // value-noise islands
    'rings', // concentric rings
    'pyramid', // stepped pyramid
    'checker', // checkerboard blocks
    'stripes', // lanes (Bazaar signature)
    'fortress', // shell + hollow core (Qila signature)
    'columns', // vertical pillars
    'dunes', // smooth waves (Sahra signature)
  ];

  static GeneratedLevel generate(FamilyId family, int seed) {
    final rng = Rng(seed);
    final f = familySpec(family);

    // Tunable knobs for this level, jittered inside the family's range.
    final ballSpeed = f.ballSpeed * rng.nextRangeDouble(0.94, 1.08);
    final paddleWidth = f.paddleWidth * rng.nextRangeDouble(0.95, 1.05);
    final hitRadius = rng.nextRange(f.hitRadiusMin, f.hitRadiusMax);
    final powerupRate = f.powerupRate * rng.nextRangeDouble(0.9, 1.15);

    // Pattern choice: family signatures get extra weight.
    var pool = List<String>.from(patterns);
    switch (family) {
      case FamilyId.nova:
        pool.addAll(['mural', 'mural', 'blobs', 'checker']);
        break;
      case FamilyId.qila:
        pool.addAll(['fortress', 'fortress', 'rings']);
        break;
      case FamilyId.jazeera:
        pool.addAll(['blobs', 'blobs', 'columns', 'rings']);
        break;
      case FamilyId.bazaar:
        pool.addAll(['stripes', 'stripes', 'checker']);
        break;
      case FamilyId.sahra:
        pool.addAll(['dunes', 'dunes', 'blobs']);
        break;
    }
    final pattern = rng.pick(pool);

    // Fill the boolean mask with the chosen shape, mirroring horizontally.
    final mask = List.generate(gridRows, (_) => List.filled(gridCols, false));
    _fillMask(mask, pattern, rng, family);

    // Density control: nudge the fill into the family's range (mirror each
    // iteration so the adjustment stays symmetric).
    _mirror(mask);
    var density = _density(mask);
    final target = (f.densityMin + f.densityMax) / 2;
    var guard = 0;
    while (guard++ < 12) {
      if (density >= f.densityMin && density <= f.densityMax) break;
      final goal = density.clamp(f.densityMin, f.densityMax);
      final delta = ((goal - density) * gridCols * gridRows).round();
      if (delta > 0) {
        _addCells(mask, rng, delta);
      } else if (delta < 0) {
        _removeCells(mask, rng, -delta);
      }
      _mirror(mask);
      density = _density(mask);
      // Tiny moves only: bail once close enough to the family target.
      if ((density - target).abs() < 0.03) break;
    }

    // HP assignment + specials.
    final grid = BrickGrid(gridCols, gridRows);
    for (var y = 0; y < gridRows; y++) {
      for (var x = 0; x < gridCols; x++) {
        if (!mask[y][x]) continue;
        var hp = _hpFor(f, pattern, x, y, rng);
        grid.hp[grid.idx(x, y)] = hp;
        grid.hp0[grid.idx(x, y)] = hp;
      }
    }
    _assignSpecials(grid, f, rng, pattern);

    grid.finalize();
    final spec = LevelSpec(
      seed: seed,
      family: family,
      ballSpeed: ballSpeed,
      paddleWidth: paddleWidth,
      hitRadius: hitRadius,
      powerupRate: powerupRate,
      paletteId: seed % 6,
    );
    return GeneratedLevel(
        spec, grid, pattern, grid.brickCount / (gridCols * gridRows), grid.totalHp);
  }

  // ---------------------------------------------------------------- shapes

  static void _fillMask(List<List<bool>> mask, String pattern, Rng rng,
      FamilyId family) {
    switch (pattern) {
      case 'mural':
        _mural(mask, rng);
        break;
      case 'blobs':
        _blobs(mask, rng);
        break;
      case 'rings':
        _rings(mask, rng);
        break;
      case 'pyramid':
        _pyramid(mask, rng);
        break;
      case 'checker':
        _checker(mask, rng);
        break;
      case 'stripes':
        _stripes(mask, rng);
        break;
      case 'fortress':
        _fortress(mask, rng);
        break;
      case 'columns':
        _columns(mask, rng);
        break;
      case 'dunes':
        _dunes(mask, rng);
        break;
    }
  }

  /// Pipeline A: procedural pixel art (own shapes) quantized to a palette.
  /// Draw 3-6 big shapes into a value buffer, quantize, threshold.
  static void _mural(List<List<bool>> mask, Rng rng) {
    final buf = List.generate(gridRows, (_) => List.filled(gridCols, 0.0));
    final shapes = rng.nextRange(3, 6);
    for (var s = 0; s < shapes; s++) {
      final cx = rng.nextDouble() * gridCols;
      final cy = rng.nextDouble() * gridRows * 0.8;
      final rx = rng.nextRangeDouble(8, 34);
      final ry = rng.nextRangeDouble(6, 26);
      final kind = rng.nextInt(3); // 0 ellipse, 1 diamond, 2 star bars
      for (var y = 0; y < gridRows; y++) {
        for (var x = 0; x < gridCols; x++) {
          double v;
          switch (kind) {
            case 0:
              v = 1.0 -
                  ((x - cx) * (x - cx) / (rx * rx) +
                          (y - cy) * (y - cy) / (ry * ry));
              break;
            case 1:
              v = 1.0 -
                  ((x - cx).abs() / rx + (y - cy).abs() / ry);
              break;
            default:
              final dx = (x - cx).abs(), dy = (y - cy).abs();
              v = 1.0 - (dx < ry || dy < rx ? 0.4 : 1.6);
          }
          if (v > 0) buf[y][x] += v;
        }
      }
    }
    // Quantize into 5 levels, keep the 4 brightest as bricks.
    for (var y = 0; y < gridRows; y++) {
      for (var x = 0; x < gridCols; x++) {
        final q = (buf[y][x] * 5).floor().clamp(0, 5);
        mask[y][x] = q >= 2;
      }
    }
  }

  static void _blobs(List<List<bool>> mask, Rng rng) {
    final centers = List.generate(
        rng.nextRange(3, 7),
        (_) => (
              x: rng.nextDouble() * gridCols,
              y: rng.nextDouble() * gridRows * 0.75,
              r: rng.nextRangeDouble(10, 30)
            ));
    for (var y = 0; y < gridRows; y++) {
      for (var x = 0; x < gridCols; x++) {
        for (final c in centers) {
          final d = (x - c.x) * (x - c.x) / (c.r * c.r) +
              (y - c.y) * (y - c.y) / (c.r * c.r);
          if (d < 1.0) {
            mask[y][x] = true;
            break;
          }
        }
      }
    }
  }

  static void _rings(List<List<bool>> mask, Rng rng) {
    final cx = gridCols / 2;
    final cy = gridRows * rng.nextRangeDouble(0.3, 0.6);
    final rings = rng.nextRange(3, 7);
    final thickness = rng.nextRangeDouble(2.5, 5.0);
    for (var y = 0; y < gridRows; y++) {
      for (var x = 0; x < gridCols; x++) {
        final r = _hypot(x - cx, (y - cy) * 1.6);
        final ringPhase = (r / thickness) % 1.0;
        if (r / thickness < rings && ringPhase < 0.55) mask[y][x] = true;
      }
    }
  }

  static void _pyramid(List<List<bool>> mask, Rng rng) {
    final steps = rng.nextRange(8, 18);
    for (var s = 0; s < steps; s++) {
      final row = gridRows - 1 - (s * gridRows) ~/ steps;
      final half = (gridCols / 2) * (s + 1) / steps;
      for (var y = row; y >= 0; y--) {
        for (var x = (gridCols / 2 - half).round();
            x < (gridCols / 2 + half).round();
            x++) {
          if (x >= 0 && x < gridCols) mask[y][x] = true;
        }
      }
    }
  }

  static void _checker(List<List<bool>> mask, Rng rng) {
    final size = rng.nextRange(6, 14);
    final offset = rng.nextInt(size);
    for (var y = 0; y < gridRows; y++) {
      for (var x = 0; x < gridCols; x++) {
        if ((((x + offset) ~/ size) + ((y + offset) ~/ size)) % 2 == 0) {
          mask[y][x] = true;
        }
      }
    }
  }

  static void _stripes(List<List<bool>> mask, Rng rng) {
    if (rng.chance(0.5)) {
      // Horizontal lanes of varying thickness.
      var y = rng.nextRange(0, 4);
      while (y < gridRows) {
        final h = rng.nextRange(3, 9);
        for (var dy = 0; dy < h && y + dy < gridRows; dy++) {
          for (var x = 0; x < gridCols; x++) {
            mask[y + dy][x] = true;
          }
        }
        y += h + rng.nextRange(2, 8);
      }
    } else {
      // Vertical bars, mirrored (mirror later completes symmetry).
      var x = 0;
      while (x < gridCols / 2) {
        final w = rng.nextRange(3, 10);
        final hFrac = rng.nextRangeDouble(0.35, 0.95);
        for (var dx = 0; dx < w && x + dx < gridCols; dx++) {
          for (var y = 0; y < gridRows * hFrac; y++) {
            mask[y][x + dx] = true;
          }
        }
        x += w + rng.nextRange(4, 12);
      }
    }
  }

  static void _fortress(List<List<bool>> mask, Rng rng) {
    final innerTop = rng.nextRange(6, 16);
    final innerBottom = gridRows - rng.nextRange(4, 14);
    final innerLeft = rng.nextRange(10, 30);
    final innerRight = gridCols - rng.nextRange(10, 30);
    // Solid block, then hollow the core and punch gate gaps.
    for (var y = 0; y < gridRows; y++) {
      for (var x = 0; x < gridCols; x++) {
        mask[y][x] = true;
      }
    }
    for (var y = innerTop; y < innerBottom; y++) {
      for (var x = innerLeft; x < innerRight; x++) {
        mask[y][x] = false;
      }
    }
    // Gates: vertical shafts from the bottom into the hollow core.
    final gates = rng.nextRange(1, 3);
    for (var g = 0; g < gates; g++) {
      final gx = rng.nextRange(
          (innerLeft + innerRight) ~/ 2 - 10, (innerLeft + innerRight) ~/ 2 + 10);
      final gw = rng.nextRange(3, 6);
      for (var y = innerBottom - 2; y < gridRows; y++) {
        for (var dx = 0; dx < gw; dx++) {
          final x = gx + dx;
          if (x >= 0 && x < gridCols) mask[y][x] = false;
        }
      }
    }
  }

  static void _columns(List<List<bool>> mask, Rng rng) {
    var x = rng.nextRange(0, 6);
    while (x < gridCols / 2) {
      final w = rng.nextRange(4, 10);
      final h = rng.nextRangeDouble(0.3, 0.9);
      for (var dx = 0; dx < w && x + dx < gridCols; dx++) {
        for (var y = 0; y < gridRows * h; y++) {
          mask[y][x + dx] = true;
        }
      }
      x += w + rng.nextRange(5, 14);
    }
  }

  static void _dunes(List<List<bool>> mask, Rng rng) {
    final waves = rng.nextRange(2, 5);
    final amps = List.generate(waves, (_) => rng.nextRangeDouble(6, 18));
    final freqs = List.generate(waves, (_) => rng.nextRangeDouble(2, 7));
    final phases =
        List.generate(waves, (_) => rng.nextDouble() * 6.283);
    for (var y = 0; y < gridRows; y++) {
      for (var x = 0; x < gridCols; x++) {
        var surface = gridRows * 0.55;
        for (var w = 0; w < waves; w++) {
          surface -= amps[w] *
              0.5 *
              (1 + _sin(x / freqs[w] + phases[w]));
        }
        if (y > surface) mask[y][x] = true;
      }
    }
    // Flip so the mass sits at the top (bricks grow downward from ceiling).
    _flipVertical(mask);
  }

  // ------------------------------------------------------------- helpers

  static int _hpFor(FamilySpec f, String pattern, int x, int y, Rng rng) {
    // Bias toward the low end; fortress shells and ring edges get tougher.
    var hp = f.hpMin;
    final t = rng.nextDouble() * rng.nextDouble(); // squared -> low bias
    hp = f.hpMin + (t * (f.hpMax - f.hpMin)).round();
    if (pattern == 'fortress' || pattern == 'rings') {
      // Edges of the grid are tougher (shell feel).
      final edge = (x < 6 || x >= gridCols - 6) ? 2 : 0;
      hp = (hp + edge).clamp(f.hpMin, f.hpMax);
    }
    return hp;
  }

  static void _assignSpecials(
      BrickGrid grid, FamilySpec f, Rng rng, String pattern) {
    if (f.explosiveRatio > 0) {
      _scatterSpecial(grid, rng, f.explosiveRatio, BrickSpecial.explosive);
    }
    if (f.steelRatio > 0 && pattern == 'fortress') {
      // Steel armor along the shell outline only.
      for (var y = 0; y < gridRows; y++) {
        for (var x = 0; x < gridCols; x++) {
          final i = grid.idx(x, y);
          if (grid.hp[i] <= 0) continue;
          final edgeNeighbor = !grid.filled(x - 1, y) ||
              !grid.filled(x + 1, y) ||
              !grid.filled(x, y - 1) ||
              !grid.filled(x, y + 1);
          if (edgeNeighbor && rng.chance(f.steelRatio * 4)) {
            grid.special[i] = BrickSpecial.steel.index;
            grid.hp[i] = steelHp;
            grid.hp0[i] = steelHp;
          }
        }
      }
    }
    if (f.regenRatio > 0) {
      _scatterSpecial(grid, rng, f.regenRatio, BrickSpecial.regen);
    }
  }

  static void _scatterSpecial(
      BrickGrid grid, Rng rng, double ratio, BrickSpecial kind) {
    for (var i = 0; i < grid.hp.length; i++) {
      if (grid.hp[i] > 0 &&
          grid.special[i] == BrickSpecial.none.index &&
          rng.chance(ratio)) {
        grid.special[i] = kind.index;
      }
    }
  }

  static void _addCells(List<List<bool>> mask, Rng rng, int n) {
    var guard = 0;
    while (n > 0 && guard++ < 40000) {
      final x = rng.nextInt(gridCols), y = rng.nextInt(gridRows);
      if (!mask[y][x]) {
        mask[y][x] = true;
        n--;
      }
    }
  }

  static void _removeCells(List<List<bool>> mask, Rng rng, int n) {
    var guard = 0;
    while (n > 0 && guard++ < 40000) {
      final x = rng.nextInt(gridCols), y = rng.nextInt(gridRows);
      if (mask[y][x]) {
        mask[y][x] = false;
        n--;
      }
    }
  }

  static void _mirror(List<List<bool>> mask) {
    for (var y = 0; y < gridRows; y++) {
      for (var x = 0; x < gridCols / 2; x++) {
        mask[y][gridCols - 1 - x] = mask[y][x];
      }
    }
  }

  static void _flipVertical(List<List<bool>> mask) {
    for (var y = 0; y < gridRows ~/ 2; y++) {
      final t = mask[y];
      mask[y] = mask[gridRows - 1 - y];
      mask[gridRows - 1 - y] = t;
    }
  }

  static double _density(List<List<bool>> mask) {
    var n = 0;
    for (var y = 0; y < gridRows; y++) {
      for (var x = 0; x < gridCols; x++) {
        if (mask[y][x]) n++;
      }
    }
    return n / (gridCols * gridRows);
  }

  static double _hypot(double a, double b) => _sqrt(a * a + b * b);
}

// Small math shims so the engine has zero external dependencies.
double _sqrt(double v) {
  if (v <= 0) return 0;
  var x = v;
  for (var i = 0; i < 24; i++) {
    x = 0.5 * (x + v / x);
  }
  return x;
}

double _sin(double v) {
  // Taylor series around [0, 2pi) - plenty accurate for level shapes.
  final pi2 = 6.283185307179586;
  var t = v % pi2;
  if (t < 0) t += pi2;
  if (t > 3.141592653589793) t -= pi2;
  final t2 = t * t;
  return t *
      (1 -
          t2 / 6 *
              (1 -
                  t2 / 20 *
                      (1 - t2 / 42 * (1 - t2 / 72 * (1 - t2 / 110)))));
}
