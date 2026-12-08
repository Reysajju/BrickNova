/// Bot simulator + pool generator (spec 7). Runs the REAL engine headless:
///  1. generates + validates candidate levels for the pool,
///  2. bot-calibrates a stratified sample (weak/medium/strong),
///  3. fits raw-features -> rating L, applies to the whole pool,
///  4. rejects levels the strong bot cannot win,
///  5. writes level_pool.json + a QA report (win rates, times, lives),
///  6. runs the QA player simulation (weak/medium/strong win-rate
///     convergence toward the 70-80% target).
library;

import 'dart:io';

import 'package:bricknova_engine/bricknova_engine.dart';

const poolTargetSize = 2000;
const calibrationPerFamily = 30; // levels bot-tested per family
const botRunsPerLevel = 4; // per bot profile
const timeCapS = 240.0;

void main() {
  final sw = Stopwatch()..start();
  stdout.writeln('== BrickNova bot sim / pool calibration ==');

  // 1) Candidates.
  final candidates = <GeneratedLevel>[];
  final seedsUsed = <int>{};
  final rng = Rng(20260101);
  var rejected = 0;
  while (candidates.length < poolTargetSize + 400) {
    final family = rng.pick(FamilyId.values);
    final seed = rng.nextInt(1 << 30);
    if (seedsUsed.contains(seed)) continue;
    seedsUsed.add(seed);
    final level = LevelValidator.generateValid(family, seed);
    if (LevelValidator.validate(level).ok) {
      candidates.add(level);
    } else {
      rejected++;
    }
  }
  stdout.writeln(
      'candidates: ${candidates.length} valid, $rejected rejected by validator');

  // 2) Stratified calibration sample.
  final sample = <GeneratedLevel>[];
  final byFamily = <FamilyId, List<GeneratedLevel>>{};
  for (final c in candidates) {
    byFamily.putIfAbsent(c.family, () => []).add(c);
  }
  for (final fam in FamilyId.values) {
    final list = byFamily[fam]!;
    for (var i = 0; i < calibrationPerFamily && i < list.length; i++) {
      sample.add(list[(i * list.length) ~/ calibrationPerFamily]);
    }
  }
  stdout.writeln('calibration sample: ${sample.length} levels');

  // 3) Bot runs on the sample.
  final profiles = [botWeak, botMedium, botStrong];
  final calib = <GeneratedLevel, double>{}; // medium-bot rating
  final report = StringBuffer();
  report.writeln('# BrickNova bot-sim QA report');
  report.writeln();
  report.writeln('Engine: real `World` simulation at 60 Hz, real paddle '
      'tracking with skill noise (aim error + reaction delay).');
  report.writeln('Runs per level and bot: $botRunsPerLevel; time cap '
      '${timeCapS}s/run.');
  report.writeln();
  report.writeln('## Win probability by family and bot (calibration sample)');
  report.writeln();
  report.writeln('| Family | Levels | Weak win% | Medium win% | Strong win% '
      '| Avg win time (s) | Avg balls lost |');
  report.writeln('|---|---|---|---|---|---|---|');

  final rejectedImpossible = <GeneratedLevel>{};
  for (final fam in FamilyId.values) {
    final levels =
        sample.where((l) => l.family == fam).toList(growable: false);
    final winCounts = [0, 0, 0];
    var ballsLost = 0;
    var winTimeSum = 0.0;
    var winTimes = 0;
    for (final level in levels) {
      for (var pi = 0; pi < profiles.length; pi++) {
        var wins = 0;
        for (var r = 0; r < botRunsPerLevel; r++) {
          final bot = BotPlayer(level.spec, profiles[pi]);
          final res = bot.run(timeCapS: timeCapS);
          ballsLost += res.paddleMisses;
          if (res.win) {
            wins++;
            winTimeSum += res.durationS;
            winTimes++;
          }
        }
        winCounts[pi] += wins;
        if (pi == 1) {
          final pMed = wins / botRunsPerLevel;
          calib[level] = ratingFromBotWinP(pMed, botMedium.sRef);
        }
        if (pi == 2 && wins == 0) rejectedImpossible.add(level);
      }
    }
    final n = levels.length * botRunsPerLevel;
    report.writeln(
        '| ${familySpec(fam).label} | ${levels.length} '
        '| ${(100 * winCounts[0] / n).toStringAsFixed(1)} '
        '| ${(100 * winCounts[1] / n).toStringAsFixed(1)} '
        '| ${(100 * winCounts[2] / n).toStringAsFixed(1)} '
        '| ${winTimes > 0 ? (winTimeSum / winTimes).toStringAsFixed(1) : '-'} '
        '| ${(ballsLost / n).toStringAsFixed(2)} |');
  }

  // 4) Fit raw features -> L (least squares on the calibrated sample).
  var sumX = 0.0, sumY = 0.0, sumXX = 0.0, sumXY = 0.0;
  final pts = <double, double>{};
  for (final e in calib.entries) {
    final x = rawDifficulty(featuresOf(e.key));
    final y = e.value;
    pts[x] = y;
    sumX += x;
    sumY += y;
    sumXX += x * x;
    sumXY += x * y;
  }
  final nPts = calib.length.toDouble();
  final slope = (nPts * sumXY - sumX * sumY) /
      (nPts * sumXX - sumX * sumX).clamp(1e-9, double.infinity);
  final intercept = (sumY - slope * sumX) / nPts;
  stdout.writeln(
      'fit: L = ${slope.toStringAsFixed(2)} * raw + ${intercept.toStringAsFixed(1)}');

  // 5) Build the pool: apply the fit; drop levels the strong bot can't win.
  final pool = <PoolEntry>[];
  for (final c in candidates) {
    if (rejectedImpossible.contains(c)) continue;
    final raw = rawDifficulty(featuresOf(c));
    final calibrated = calib[c];
    final l = calibrated ?? (slope * raw + intercept);
    pool.add(PoolEntry(c.spec, l.clamp(600.0, 2400.0)));
  }
  pool.sort((a, b) => a.rating.compareTo(b.rating));
  stdout.writeln('pool: ${pool.length} levels '
      '(strong-bot-unwinnable rejected: ${rejectedImpossible.length})');
  report.writeln();
  report.writeln('## Pool rating distribution');
  report.writeln();
  report.writeln('- Levels: ${pool.length}');
  report.writeln('- Rating L min / median / max: '
      '${pool.first.rating.toStringAsFixed(0)} / '
      '${pool[pool.length ~/ 2].rating.toStringAsFixed(0)} / '
      '${pool.last.rating.toStringAsFixed(0)}');
  final bands = <String, int>{};
  for (final p in pool) {
    final b = (p.rating / 200).floor() * 200;
    bands['L $b-${b + 199}'] = (bands['L $b-${b + 199}'] ?? 0) + 1;
  }
  final sortedBands = bands.keys.toList()..sort();
  for (final b in sortedBands) {
    report.writeln('- $b: ${bands[b]} levels');
  }
  final perFamily = <FamilyId, int>{};
  for (final p in pool) {
    perFamily[p.spec.family] = (perFamily[p.spec.family] ?? 0) + 1;
  }
  for (final e in perFamily.entries) {
    report.writeln(
        '- ${familySpec(e.key).label}: ${e.value} levels');
  }

  // 6) QA player simulation: does win rate converge to target?
  report.writeln();
  report.writeln('## Player simulation (QA checklist)');
  report.writeln();
  report.writeln('Virtual players (weak / medium / strong bots as player '
      'models) play 40 levels through the REAL selector, skill model and '
      'live assist. Target average win rate is 70-80%.');
  report.writeln();
  report.writeln('| Player | Levels | Wins | Win rate | Win rate first 15 | '
      'Win rate last 25 | Avg L played | S final |');
  report.writeln('|---|---|---|---|---|---|---|---|');
  final levelPool = LevelPool(pool);
  for (final prof in profiles) {
    final row = _simulatePlayer(levelPool, prof);
    report.writeln('| ${row.name} | 40 | ${row.wins} | '
        '${(100 * row.winRate).toStringAsFixed(0)}% | '
        '${(100 * row.winRateFirst15).toStringAsFixed(0)}% | '
        '${(100 * row.winRateLast25).toStringAsFixed(0)}% | '
        '${row.avgL.toStringAsFixed(0)} | ${row.sFinal.toStringAsFixed(0)} |');
  }

  report.writeln();
  report.writeln('## Notes');
  report.writeln();
  report.writeln('- Ratings are computed by the medium bot (S_ref 1000) and '
      'a least-squares fit from raw difficulty features for the rest of '
      'the pool.');
  report.writeln('- The QA player sim uses the same `Selector`, `SkillModel`, '
      'and `LiveAssist` classes the app uses - no separate logic.');
  report.writeln('- Generated at ${DateTime.now().toUtc().toIso8601String()} '
      '(sim wall time ${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)}s).');

  File('level_pool.json').writeAsStringSync(levelPool.encode());
  File('bot_sim_report.md').writeAsStringSync(report.toString());
  stdout.writeln('wrote level_pool.json (${pool.length} levels)');
  stdout.writeln('wrote bot_sim_report.md');
  stdout.writeln('done in ${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)}s');
}

int max(int a, int b) => a > b ? a : b;

class PlayerSimRow {
  final String name;
  final int wins;
  final double winRate;
  final double winRateFirst15;
  final double winRateLast25;
  final double avgL;
  final double sFinal;
  const PlayerSimRow(this.name, this.wins, this.winRate,
      this.winRateFirst15, this.winRateLast25, this.avgL, this.sFinal);
}

/// One virtual player: bot drives the world; the difficulty stack drives
/// level choice exactly like the app does.
PlayerSimRow _simulatePlayer(LevelPool pool, BotProfile profile) {
  final cfg = const RemoteConfigData();
  final selector = Selector(pool, cfg);
  final skill = SkillModel();
  final assist = LiveAssist(cfg);
  final churn = ChurnState();
  final rng = Rng(987654 + profile.sRef.toInt());
  var wins = 0;
  var winsFirst15 = 0;
  var lSum = 0.0;
  for (var levelNumber = 1; levelNumber <= 40; levelNumber++) {
    churn.reason = RescueReason.none;
    final pT = selector.targetWinP(levelNumber, skill, churn: churn,
        avgSessionS: null, sessionS: null);
    final spec = selector.pick(levelNumber, skill.s, pT, rng);
    final rating = pool.entries
        .firstWhere((e) => e.spec.seed == spec.seed,
            orElse: () => PoolEntry(spec, 1000))
        .rating;
    lSum += rating;
    final knobs = assist.adjust(skill, churnRescue: churn.active);
    final bot = BotPlayer(spec, profile, lives: knobs.lives);
    if (churn.active) {
      // Spec 8.4: rescue grants 1 free starter power-up (the app does this
      // too) - model it here so the sim matches real behavior.
      bot.world.spawnDrop(PowerUpKind.multi);
    }
    final res = bot.run(timeCapS: timeCapS);
    final result = SkillModel.resultScore(
      win: res.win,
      livesLeft: res.livesLeft,
      livesMax: knobs.lives,
      clearFraction: res.win ? 1.0 : bot.world.grid.clearFraction,
      fastClear: res.win && res.durationS < 45,
      noMisses: res.win && res.paddleMisses == 0,
    );
    skill.update(result, skill.expectedWin(rating));
    if (res.win) {
      wins++;
      if (levelNumber <= 15) winsFirst15++;
    }
  }
  return PlayerSimRow(
    profile.name,
    wins,
    wins / 40,
    winsFirst15 / 15,
    (wins - winsFirst15) / 25,
    lSum / 40,
    skill.s,
  );
}
