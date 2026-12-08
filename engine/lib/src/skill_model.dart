/// Hidden player skill model (spec 6) - Elo-like, partial credit results.
library;

class SkillModel {
  double s; // skill rating, start 1000
  int levelsPlayed;
  List<bool> recentResults; // last N wins/losses for assist + churn logic

  static const double start = 1000;
  static const double min = 600, max = 2400;

  SkillModel({double? skill, this.levelsPlayed = 0, List<bool>? recent})
      : s = skill ?? start,
        recentResults = recent ?? [];

  /// Expected win probability vs a level rated L.
  double expectedWin(double l) => 1 / (1 + _pow10((l - s) / 400));

  /// Result score with partial credit (spec 6.2).
  static double resultScore({
    required bool win,
    required int livesLeft,
    required int livesMax,
    required double clearFraction,
    bool quit = false,
    bool fastClear = false,
    bool noMisses = false,
  }) {
    double result;
    if (win) {
      result = 0.7 + 0.3 * (livesLeft / livesMax.clamp(1, 99));
    } else {
      result = 0.3 * clearFraction;
    }
    if (quit) result = 0.25;
    if (fastClear && win) result += 0.05;
    if (noMisses && win) result += 0.05;
    return result.clamp(0.0, 1.0);
  }

  /// Skill update (spec 6.3). Returns the new value.
  double update(double result, double expectedWinP) {
    final k = levelsPlayed < 10
        ? 48.0
        : levelsPlayed < 40
            ? 24.0
            : 16.0;
    s += k * (result - expectedWinP);
    s = s.clamp(min, max);
    levelsPlayed++;
    recentResults.add(result >= 0.5);
    if (recentResults.length > 8) recentResults.removeAt(0);
    return s;
  }

  double get recentWinRate {
    if (recentResults.isEmpty) return 0.75;
    var w = 0;
    for (final r in recentResults) {
      if (r) w++;
    }
    return w / recentResults.length;
  }

  int get lossesInARow {
    var n = 0;
    for (var i = recentResults.length - 1; i >= 0; i--) {
      if (recentResults[i]) break;
      n++;
    }
    return n;
  }

  int get winsInARow {
    var n = 0;
    for (var i = recentResults.length - 1; i >= 0; i--) {
      if (!recentResults[i]) break;
      n++;
    }
    return n;
  }

  Map<String, dynamic> toJson() => {
        's': s,
        'levelsPlayed': levelsPlayed,
        'recent': recentResults,
      };

  factory SkillModel.fromJson(Map<String, dynamic> j) => SkillModel(
        skill: (j['s'] as num?)?.toDouble(),
        levelsPlayed: (j['levelsPlayed'] as num?)?.toInt() ?? 0,
        recent: (j['recent'] as List?)?.map((e) => e as bool).toList(),
      );
}

double _pow10(double v) {
  // 10^v = e^(v ln10)
  final e = 2.718281828459045;
  final ln10 = 2.302585092994046;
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
