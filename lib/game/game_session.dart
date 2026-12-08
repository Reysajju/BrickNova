import 'dart:convert';

import 'package:bricknova_engine/bricknova_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../services/analytics_service.dart';
import '../services/storage_service.dart';
import 'game_settings.dart';

/// Campaign progress + difficulty stack state (everything the engine's
/// selector / skill model / assist need between levels). Persisted as one
/// JSON blob.
class CampaignState {
  SkillModel skill = SkillModel();
  int levelNumber = 1;
  int bestScore = 0;
  int totalScore = 0;
  DailyState daily = DailyState();
  List<Map<String, dynamic>> leaderboardJson = [];
  int banditArm = -1;
  GameSettings settings = GameSettings.defaults();
  List<String> recentLosses = []; // ISO dates, churn signal

  Map<String, dynamic> toJson() => {
        'skill': skill.toJson(),
        'levelNumber': levelNumber,
        'bestScore': bestScore,
        'totalScore': totalScore,
        'daily': daily.toJson(),
        'leaderboard': leaderboardJson,
        'banditArm': banditArm,
        'settings': settings.toJson(),
      };

  static CampaignState fromJson(Map<String, dynamic> j) {
    final s = CampaignState();
    if (j.containsKey('skill')) {
      s.skill = SkillModel.fromJson(
          (j['skill'] as Map).cast<String, dynamic>());
    }
    s.levelNumber = (j['levelNumber'] as num?)?.toInt() ?? 1;
    s.bestScore = (j['bestScore'] as num?)?.toInt() ?? 0;
    s.totalScore = (j['totalScore'] as num?)?.toInt() ?? 0;
    if (j.containsKey('daily')) {
      s.daily = DailyState.fromJson(
          (j['daily'] as Map).cast<String, dynamic>());
    }
    s.leaderboardJson =
        ((j['leaderboard'] as List?) ?? []).cast<Map<String, dynamic>>();
    s.banditArm = (j['banditArm'] as num?)?.toInt() ?? -1;
    if (j.containsKey('settings')) {
      s.settings = GameSettings.fromJson(
          (j['settings'] as Map).cast<String, dynamic>());
    }
    return s;
  }
}

/// One level ready to play: spec + rating + churn context + assist knobs.
class NextLevel {
  final LevelSpec spec;
  final double rating;
  final double targetP;
  final bool rescue;
  final AssistKnobs knobs;
  final String name;
  const NextLevel(this.spec, this.rating, this.targetP, this.rescue,
      this.knobs, this.name);
}

/// Bridges the engine to app services: loads the calibrated level pool,
/// picks levels, applies live-assist knobs, reports results, tracks
/// telemetry, decides interstitials (policy enforced in AdsService).
class GameSession {
  final StorageService storage;
  final AnalyticsService analytics;
  final LevelPool? presetPool; // tests inject a small pool to skip asset IO

  late LevelPool pool;
  late Selector selector;
  late LiveAssist assist;
  final ChurnState churn = ChurnState();
  final Rng rng = Rng(DateTime.now().millisecondsSinceEpoch & 0x3FFFFFFF);
  CampaignState state = CampaignState();
  bool loaded = false;

  GameSession(
      {StorageService? storage,
      AnalyticsService? analytics,
      this.presetPool})
      : storage = storage ?? StorageService(),
        analytics = analytics ?? AnalyticsService.disabled();

  /// Load the calibrated pool (assets/level_pool.json) + saved progress.
  Future<void> load() async {
    if (loaded) return;
    pool = presetPool ?? await _loadPoolAsset();
    selector = Selector(pool, const RemoteConfigData());
    assist = LiveAssist(const RemoteConfigData());
    final saved = await storage.load();
    if (saved.isNotEmpty) {
      try {
        state = CampaignState.fromJson(saved);
      } catch (_) {
        // Corrupt save: fresh start rather than crash.
      }
    }
    // Bandit arm (spec 13.1): assign a win-rate target arm to new users.
    if (state.banditArm < 0) {
      final bandit = Bandit(targets: const [0.65, 0.75, 0.85]);
      state.banditArm = bandit.assign(rng);
    }
    loaded = true;
  }

  static Future<LevelPool> _loadPoolAsset() async {
    try {
      final raw = await rootBundle.loadString('assets/level_pool.json');
      return LevelPool.fromJson(raw);
    } catch (e) {
      debugPrint('BrickNova: pool asset missing, generating on the fly ($e)');
      return _fallbackPool();
    }
  }

  static LevelPool _fallbackPool() {
    final entries = <PoolEntry>[];
    for (var i = 0; i < 120; i++) {
      final family = FamilyId.values[i % FamilyId.values.length];
      final level = LevelValidator.generateValid(family, 9000 + i * 131);
      entries.add(PoolEntry(level.spec, 800 + (i % 6) * 120));
    }
    return LevelPool(entries);
  }

  // ------------------------------------------------------------------ pick

  /// Rating lookup for a spec (pool entry or generated).
  double ratingOf(LevelSpec spec) {
    for (final e in pool.entries) {
      if (e.spec.seed == spec.seed) return e.rating;
    }
    return 1000;
  }

  /// Choose the next campaign level (auto-difficulty: pacing cycle + skill
  /// + churn rescue + streak escalation + live assist).
  NextLevel nextLevel() {
    churn.reason = RescueReason.none;
    final pT = selector.targetWinP(
      state.levelNumber,
      state.skill,
      churn: churn,
    );
    final spec = selector.pick(state.levelNumber, state.skill.s, pT, rng);
    final rating = ratingOf(spec);
    final knobs = assist.adjust(state.skill, churnRescue: churn.active);
    final name = spec.displayName(state.levelNumber);
    analytics.send(TelemetryEvent.levelStart(
      levelNumber: state.levelNumber,
      family: spec.family.name,
      seed: spec.seed,
      levelRating: rating,
      skill: state.skill.s,
      pExpected: state.skill.expectedWin(rating),
      knobs: knobs.toJson(),
    ));
    if (churn.active) {
      analytics.send(TelemetryEvent.churnRescue(churn.reason.name));
    }
    return NextLevel(spec, rating, pT, churn.active, knobs, name);
  }

  /// Today's daily challenge: same level for all players on the same date.
  NextLevel dailyChallenge(DateTime now) {
    final iso = '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final seed = Rewards.dailyChallengeSeed(iso);
    final family = FamilyId.values[seed % FamilyId.values.length];
    final level = LevelValidator.generateValid(family, seed);
    return NextLevel(level.spec, 1000, 0.75, false,
        AssistKnobs(), 'Daily-$iso');
  }

  /// Apply assist knobs to a spec (clone with adjusted tunables).
  LevelSpec applyKnobs(LevelSpec spec, AssistKnobs knobs) => LevelSpec(
        seed: spec.seed,
        family: spec.family,
        ballSpeed: spec.ballSpeed * knobs.ballSpeed,
        paddleWidth: (spec.paddleWidth * knobs.paddleWidth)
            .clamp(0.08, 0.45),
        hitRadius: spec.hitRadius,
        powerupRate: spec.powerupRate * knobs.powerupRate,
        paletteId: spec.paletteId,
      );

  // --------------------------------------------------------------- results

  /// Report a finished level. Returns the skill's expected win probability
  /// that was used (for telemetry parity).
  void reportResult({
    required NextLevel level,
    required LevelResult result,
    required int score,
    required bool dailyChallenge,
  }) {
    if (!dailyChallenge) {
      final expected = state.skill.expectedWin(level.rating);
      final res = SkillModel.resultScore(
        win: result.win,
        livesLeft: result.livesLeft,
        livesMax: result.livesMax,
        clearFraction: result.clearFraction,
        quit: result.quit,
        fastClear: result.win && result.durationS < 45,
        noMisses: result.win && result.paddleMisses == 0,
      );
      state.skill.update(res, expected);
      if (result.win) {
        state.levelNumber++;
        state.totalScore += score;
        if (score > state.bestScore) state.bestScore = score;
      }
      analytics.send(TelemetryEvent.levelEnd(
        levelNumber: state.levelNumber,
        result: result.quit
            ? 'quit'
            : result.win
                ? 'win'
                : 'lose',
        livesLeft: result.livesLeft,
        clearFraction: result.clearFraction,
        durationS: result.durationS,
        paddleMisses: result.paddleMisses,
        comboMax: result.comboMax,
      ));
    } else {
      if (result.win) {
        state.daily.dailyChallengeBestScore =
            score > state.daily.dailyChallengeBestScore
                ? score
                : state.daily.dailyChallengeBestScore;
      }
    }
    if (result.quit) {
      state.recentLosses.add(DateTime.now().toIso8601String());
      if (state.recentLosses.length > 10) state.recentLosses.removeAt(0);
    }
    _save();
  }

  void addLeaderboardScore(String name, int score, int level) {
    state.leaderboardJson.add({
      'name': name,
      'score': score,
      'level': level,
      'date': DateTime.now().toIso8601String().substring(0, 10),
    });
    _save();
  }

  List<LeaderboardEntry> get leaderboard {
    try {
      return Rewards.loadLeaderboard(
          jsonEncode(state.leaderboardJson));
    } catch (_) {
      return const [];
    }
  }

  /// Daily login reward (spec 10.8). Returns the granted reward or 0.
  int claimDailyReward(DateTime now) {
    final today = now.millisecondsSinceEpoch ~/ 86400000;
    return Rewards.claimDaily(state.daily, today);
  }

  bool get dailyChallengeDone {
    final today =
        DateTime.now().millisecondsSinceEpoch ~/ 86400000;
    return state.daily.lastDailyChallengeDay == today;
  }

  void markDailyChallengeDone() {
    state.daily.lastDailyChallengeDay =
        DateTime.now().millisecondsSinceEpoch ~/ 86400000;
    _save();
  }

  void updateSettings(GameSettings s) {
    state.settings = s;
    _save();
  }

  Future<void> _save() async {
    await storage.save(state.toJson());
  }
}
