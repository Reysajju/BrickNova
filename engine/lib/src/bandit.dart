/// Epsilon-greedy bandit (spec 13.1): picks which overall win-rate target a
/// new user gets (0.65 / 0.75 / 0.85). Assignments + outcomes are persisted
/// locally and reported through telemetry for server-side aggregation.
library;

import 'rng.dart';

class BanditArm {
  final double targetP;
  int trials;
  double rewardSum; // normalized 0..1 (D1 retention proxy etc.)
  BanditArm(this.targetP, this.trials, this.rewardSum);
}

class Bandit {
  final List<BanditArm> arms;
  final double epsilon; // explore rate
  int assignedArm = -1;

  Bandit({required List<double> targets, this.epsilon = 0.1})
      : arms = [for (final t in targets) BanditArm(t, 0, 0)];

  /// Assign an arm to a new user.
  int assign(Rng rng) {
    if (rng.nextDouble() < epsilon) {
      assignedArm = rng.nextInt(arms.length); // explore
    } else {
      // Exploit: highest mean reward among tried arms.
      var bestMean = -1.0;
      var best = 0;
      for (var i = 0; i < arms.length; i++) {
        final mean = arms[i].trials > 0
            ? arms[i].rewardSum / arms[i].trials
            : 0.0;
        if (mean > bestMean) {
          bestMean = mean;
          best = i;
        }
      }
      assignedArm = best;
    }
    return assignedArm;
  }

  /// Record an outcome for the assigned arm (locally aggregated).
  void record(int arm, double reward) {
    if (arm < 0 || arm >= arms.length) return;
    arms[arm] = BanditArm(
        arms[arm].targetP, arms[arm].trials + 1, arms[arm].rewardSum + reward);
  }

  double targetFor(int arm) => arms[arm].targetP;
}
