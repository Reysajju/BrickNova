/// Next-level selection (spec 8): pacing cycle, pool pick with variety
/// constraints, churn rescue, streak escalation. Never hand-authored.
library;

import 'dart:convert';

import 'families.dart';
import 'level.dart';
import 'level_validator.dart';
import 'remote_config.dart';
import 'rng.dart';
import 'skill_model.dart';

class PoolEntry {
  final LevelSpec spec;
  final double rating; // L, bot-calibrated
  const PoolEntry(this.spec, this.rating);

  Map<String, dynamic> toJson() => {...spec.toJson(), 'L': rating};
}

class LevelPool {
  final List<PoolEntry> entries;
  LevelPool(this.entries);

  static LevelPool fromJson(String json) {
    final list = jsonDecode(json) as List;
    return LevelPool([
      for (final e in list)
        PoolEntry(
          LevelSpec.fromJson((e as Map).cast<String, dynamic>()),
          (e['L'] as num).toDouble(),
        )
    ]);
  }

  String encode() => const JsonEncoder.withIndent('  ').convert(
      [for (final e in entries) e.toJson()]);
}

enum RescueReason { none, twoLosses, threeOfFive, shortSession, quit }

class ChurnState {
  RescueReason reason = RescueReason.none;
  bool get active => reason != RescueReason.none;
}

class Selector {
  final LevelPool pool;
  final RemoteConfigData cfg;
  final Set<int> playedSeeds = {};
  final List<FamilyId> recentFamilies = [];
  final List<int> recentPalettes = [];

  Selector(this.pool, this.cfg);

  /// Target win probability for the player's next level (spec 8.1-8.2, 8.4,
  /// 8.5). Boss slots come from the pacing cycle; rescue and streak adjust.
  double targetWinP(
    int levelNumber,
    SkillModel skill, {
    required ChurnState churn,
    double? avgSessionS,
    double? sessionS,
  }) {
    // Churn rescue checks (spec 8.4).
    if (skill.lossesInARow >= 2) churn.reason = RescueReason.twoLosses;
    final last5 = skill.recentResults.length >= 5
        ? skill.recentResults.sublist(skill.recentResults.length - 5)
        : <bool>[];
    final losses5 = last5.where((w) => !w).length;
    if (losses5 >= 3 && churn.reason == RescueReason.none) {
      churn.reason = RescueReason.threeOfFive;
    }
    if (avgSessionS != null &&
        sessionS != null &&
        sessionS < avgSessionS * 0.5 &&
        churn.reason == RescueReason.none &&
        sessionS < 120) {
      churn.reason = RescueReason.shortSession;
    }
    if (churn.active) {
      return cfg.churnRescueP; // 0.92 - invisible relief
    }

    // Streak escalation (spec 8.5): bored strong players get -0.05.
    final wins = skill.winsInARow;
    final streakBonus = wins >= 5 ? -0.05 : 0.0;

    // Every 25th level: bigger boss (slightly above the hard slot).
    if (levelNumber % 25 == 0) return (0.50 + streakBonus).clamp(0.4, 0.95);

    final slot = (levelNumber - 1) % 5; // pacing cycle repeats every 5
    final base = cfg.targetP[slot];
    return (base + streakBonus).clamp(0.4, 0.95);
  }

  /// Desired rating for the target win probability (spec 8.3).
  double targetRating(double skill, double pT) {
    final p = pT.clamp(0.02, 0.98);
    return skill - 400 * _log10(p / (1 - p));
  }

  /// Pick the pool level closest to L_target with the variety constraints.
  /// Falls back to generating a fresh level if the pool is exhausted.
  LevelSpec pick(int levelNumber, double skill, double pT, Rng rng) {
    final lTarget = targetRating(skill, pT);
    PoolEntry? best;
    var bestCost = double.infinity;
    for (final e in pool.entries) {
      if (playedSeeds.contains(e.spec.seed)) continue;
      // No same family more than 2 in a row.
      if (recentFamilies.length >= 2 &&
          recentFamilies.last == e.spec.family &&
          recentFamilies[recentFamilies.length - 2] == e.spec.family) {
        continue;
      }
      var cost = (e.rating - lTarget).abs();
      // Prefer palette variety: small penalty for recently used palettes.
      if (recentPalettes.contains(e.spec.paletteId)) cost += 40;
      if (best == null || cost < bestCost) {
        best = e;
        bestCost = cost;
      }
    }
    final spec = best?.spec ??
        LevelValidator.generateValid(
                rng.pick(FamilyId.values), rng.nextInt(1 << 30))
            .spec;
    playedSeeds.add(spec.seed);
    recentFamilies.add(spec.family);
    if (recentFamilies.length > 4) recentFamilies.removeAt(0);
    recentPalettes.add(spec.paletteId);
    if (recentPalettes.length > 3) recentPalettes.removeAt(0);
    return spec;
  }

  /// Slot for display: which pacing slot is this level (1..5).
  int cycleSlot(int levelNumber) => ((levelNumber - 1) % 5) + 1;
}

double _log10(double v) {
  const ln10 = 2.302585092994046;
  var x = (v - 1) / (v + 1);
  final x2 = x * x;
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
