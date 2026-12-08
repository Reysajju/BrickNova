/// Remote Config keys + safe hardcoded defaults (spec 13). Firebase Remote
/// Config can override these live; the game always works offline on these.
library;

import 'constants.dart' as c;

class RemoteConfigData {
  // Pacing cycle: target win probability per slot, repeats every 5 levels.
  final List<double> targetP; // [0.85, 0.80, 0.70, 0.55, 0.90]
  final List<double> kFactor; // [48, 24, 16]
  final double churnRescueP; // 0.92
  final int interstitialEveryN;
  final int interstitialMinGapS;
  final int interstitialFirstLevel;
  final String effectsLevel; // full | reduced
  final double assistBallSpeedMin;
  final double assistBallSpeedMax;
  final double assistPaddleWidthMin;
  final double assistPaddleWidthMax;
  final double assistPowerupRateMin;
  final double assistPowerupRateMax;
  final int livesMin;
  final int livesMax;
  final bool dailyChallengeEnabled;
  final double banditArmA; // 0.65 target arm
  final double banditArmB; // 0.75 target arm
  final double banditArmC; // 0.85 target arm

  const RemoteConfigData({
    this.targetP = const [0.85, 0.80, 0.70, 0.55, 0.90],
    this.kFactor = const [48, 24, 16],
    this.churnRescueP = 0.92,
    this.interstitialEveryN = c.interstitialEveryN,
    this.interstitialMinGapS = c.interstitialMinGapS,
    this.interstitialFirstLevel = c.interstitialFirstLevel,
    this.effectsLevel = 'full',
    this.assistBallSpeedMin = 0.90,
    this.assistBallSpeedMax = 1.15,
    this.assistPaddleWidthMin = 0.90,
    this.assistPaddleWidthMax = 1.20,
    this.assistPowerupRateMin = 0.70,
    this.assistPowerupRateMax = 1.60,
    this.livesMin = 3,
    this.livesMax = 4,
    this.dailyChallengeEnabled = true,
    this.banditArmA = 0.65,
    this.banditArmB = 0.75,
    this.banditArmC = 0.85,
  });

  Map<String, dynamic> describe() => {
        'target_p': targetP,
        'k_factor': kFactor,
        'churn_rescue_p': churnRescueP,
        'interstitial_every_n_levels': interstitialEveryN,
        'interstitial_min_gap_s': interstitialMinGapS,
        'interstitial_first_level': interstitialFirstLevel,
        'effects_level': effectsLevel,
        'assist_clamps': {
          'ball_speed': [assistBallSpeedMin, assistBallSpeedMax],
          'paddle_width': [assistPaddleWidthMin, assistPaddleWidthMax],
          'powerup_rate': [assistPowerupRateMin, assistPowerupRateMax],
        },
        'lives': [livesMin, livesMax],
        'bandit_arms': [banditArmA, banditArmB, banditArmC],
      };
}
