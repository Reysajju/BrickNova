/// Deterministic RNG (mulberry32) - same seed always gives the same level,
/// on every platform, so seeds fully define a level.
library;

class Rng {
  int _state;

  Rng(int seed) : _state = seed & 0xFFFFFFFF;

  /// Next float in [0, 1).
  double nextDouble() {
    _state = (_state + 0x6D2B79F5) & 0xFFFFFFFF;
    int t = _state;
    t = ((t ^ (t >>> 15)) * t) & 0xFFFFFFFF;
    t = (t ^ (t + ((t ^ (t >>> 7)) * 61 & 0xFFFFFFFF))) & 0xFFFFFFFF;
    return ((t ^ (t >>> 14)) & 0xFFFFFFFF) / 4294967296.0;
  }

  /// Next int in [0, max).
  int nextInt(int max) {
    assert(max > 0);
    return (nextDouble() * max).floor().clamp(0, max - 1);
  }

  /// Next int in in, max] inclusive.
  int nextRange(int min, int max) => min + nextInt(max - min + 1);

  /// Next double in in, max).
  double nextRangeDouble(double min, double max) =>
      min + nextDouble() * (max - min);

  bool chance(double p) => nextDouble() < p;

  /// Pick a random element.
  T pick<T>(List<T> list) => list[nextInt(list.length)];

  /// Approximate normal distribution (sum of 3 uniforms).
  double nextGaussian() =>
      (nextDouble() + nextDouble() + nextDouble() - 1.5);
}
