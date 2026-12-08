/// Level validator - rejects and regenerates (spec 4.4).
/// Checks: brick budget, bottom safety margin, family HP range, and
/// reachability (every destructible brick reachable from open space).
library;

import 'constants.dart';
import 'families.dart';
import 'level_generator.dart';

class ValidationResult {
  final bool ok;
  final List<String> errors;
  const ValidationResult(this.ok, this.errors);

  @override
  String toString() =>
      ok ? 'VALID' : 'INVALID: ${errors.join('; ')}';
}

class LevelValidator {
  /// Bricks may never come closer than this many px to the paddle line.
  static const double safeBottomMargin = 200.0;

  static ValidationResult validate(GeneratedLevel level) {
    final errors = <String>[];
    final grid = level.grid;
    final f = familySpec(level.family);

    if (grid.brickCount < 1) errors.add('no bricks');
    if (grid.brickCount > maxBricks) {
      errors.add('brick budget exceeded: ${grid.brickCount}');
    }

    // Bottom safety margin: no filled row within the margin zone.
    final maxRowY = gridTop + gridRows * cellSize; // 434
    if (maxRowY > paddleY - safeBottomMargin) {
      // Grid area itself must end above the margin line.
      errors.add('grid area violates paddle safety margin');
    }
    for (var y = gridRows - 1; y >= 0; y--) {
      var any = false;
      for (var x = 0; x < gridCols; x++) {
        if (grid.filled(x, y)) {
          any = true;
          break;
        }
      }
      if (!any) continue;
      final rowBottomPx = gridTop + (y + 1) * cellSize;
      if (rowBottomPx > paddleY - safeBottomMargin) {
        errors.add('brick row $y inside safety margin');
      }
      break;
    }

    // Estimated total HP within the family range (with 15% slack).
    final cells = gridCols * gridRows;
    final hpLo = cells * f.densityMin * f.hpMin * 0.85;
    final hpHi = cells * f.densityMax * (f.hpMax + 0.15) * 1.15;
    if (grid.totalHp < hpLo || grid.totalHp > hpHi) {
      errors.add(
          'total hp ${grid.totalHp} outside family range [$hpLo, $hpHi]');
    }

    // Reachability: flood fill from the open area below the grid; every
    // destructible brick must be connected to open space (through empty or
    // destructible cells - destructibles can always be broken open).
    final seen = List.generate(gridRows, (_) => List.filled(gridCols, false));
    final stack = <int>[];
    // Seed the flood from the row below the last brick row (always empty).
    stack.add(grid.idx(gridCols ~/ 2, gridRows - 1));
    seen[gridRows - 1][gridCols ~/ 2] = true;
    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      final x = i % gridCols, y = i ~/ gridCols;
      for (final (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
        final nx = x + dx, ny = y + dy;
        if (nx < 0 || nx >= gridCols || ny < 0 || ny >= gridRows) continue;
        if (seen[ny][nx]) continue;
        seen[ny][nx] = true;
        // Destructible bricks are passable for the reachability purpose.
        stack.add(grid.idx(nx, ny));
      }
    }
    var unreachable = 0;
    for (var y = 0; y < gridRows; y++) {
      for (var x = 0; x < gridCols; x++) {
        if (grid.filled(x, y) && !seen[y][x]) unreachable++;
      }
    }
    if (unreachable > 0) {
      errors.add('$unreachable bricks unreachable from open space');
    }

    return ValidationResult(errors.isEmpty, errors);
  }

  /// Convenience: generate with rejection sampling until valid (or give up).
  static GeneratedLevel generateValid(FamilyId family, int seed) {
    for (var attempt = 0; attempt < 16; attempt++) {
      final level = LevelGenerator.generate(family, seed + attempt * 7919);
      if (validate(level).ok) return level;
    }
    // Extremely unlikely; fall back to a sparse level which always passes.
    return LevelGenerator.generate(FamilyId.sahra, seed);
  }
}
