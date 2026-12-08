/// Retention rewards: daily login ladder (7 days), daily challenge seed,
/// win streaks, local leaderboard. No dates are faked - computed from
/// the device clock passed in by the caller.
library;

import 'dart:convert';

class LeaderboardEntry {
  final String name;
  final int score;
  final int level;
  final String date; // YYYY-MM-DD
  const LeaderboardEntry(this.name, this.score, this.level, this.date);

  Map<String, dynamic> toJson() =>
      {'name': name, 'score': score, 'level': level, 'date': date};
}

class DailyState {
  int lastClaimDay = -1; // epoch day of last daily reward claim
  int ladderDay = 0; // 0..6 position on the 7-day reward ladder
  int streak = 0;
  int lastDailyChallengeDay = -1;
  int dailyChallengeBestScore = 0;

  DailyState();

  Map<String, dynamic> toJson() => {
        'lastClaimDay': lastClaimDay,
        'ladderDay': ladderDay,
        'streak': streak,
        'lastDailyChallengeDay': lastDailyChallengeDay,
        'dailyChallengeBestScore': dailyChallengeBestScore,
      };

  factory DailyState.fromJson(Map<String, dynamic> j) => DailyState()
    ..lastClaimDay = (j['lastClaimDay'] as num?)?.toInt() ?? -1
    ..ladderDay = (j['ladderDay'] as num?)?.toInt() ?? 0
    ..streak = (j['streak'] as num?)?.toInt() ?? 0
    ..lastDailyChallengeDay =
        (j['lastDailyChallengeDay'] as num?)?.toInt() ?? -1
    ..dailyChallengeBestScore =
        (j['dailyChallengeBestScore'] as num?)?.toInt() ?? 0;
}

/// Reward ladder values for 7 days (score bonuses; day 7 is the chest).
const List<int> dailyRewardLadder = [100, 150, 200, 250, 300, 400, 777];

class Rewards {
  /// Claim today's reward. Returns the ladder reward granted, or 0 if
  /// already claimed today or [todayEpochDay] is invalid.
  static int claimDaily(DailyState state, int todayEpochDay) {
    if (state.lastClaimDay == todayEpochDay) return 0;
    if (state.lastClaimDay == todayEpochDay - 1) {
      state.streak++;
    } else {
      state.streak = 1;
    }
    final reward = dailyRewardLadder[state.ladderDay];
    state.ladderDay = (state.ladderDay + 1) % 7;
    state.lastClaimDay = todayEpochDay;
    return reward;
  }

  /// Daily challenge level: same seed for all players on the same date
  /// (spec 10.8). Deterministic from the date.
  static int dailyChallengeSeed(String isoDate) {
    var h = 2166136261;
    for (final c in isoDate.codeUnits) {
      h = (h ^ c) * 16777619 & 0x7FFFFFFF;
    }
    return h & 0x3FFFFFFF;
  }

  static List<LeaderboardEntry> loadLeaderboard(String json) {
    final list = jsonDecode(json) as List;
    return [
      for (final e in list)
        LeaderboardEntry(e['name'], e['score'], e['level'], e['date'])
    ]..sort((a, b) => b.score.compareTo(a.score));
  }

  static String saveLeaderboard(List<LeaderboardEntry> entries) =>
      jsonEncode([for (final e in entries.take(50)) e.toJson()]);
}
