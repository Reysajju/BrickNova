/// Power-up types, drop weights, durations, and special brick kinds.
library;

enum PowerUpKind {
  wide, // wider paddle
  slow, // slower ball
  multi, // split into 3 balls
  fire, // fireball pierces bricks
  life, // +1 life
  magnet, // paddle holds the ball, tap to release
  laser, // paddle fires twin lasers
  hardfloor, // energy floor bounces the ball back up N times
  jackpot, // rare 3% mega drop: 2-3 random effects at once
}

const powerUpMeta = <PowerUpKind, ({double weight, double duration, String label})>{
  PowerUpKind.wide: (weight: 20, duration: 12.0, label: 'Wide Paddle'),
  PowerUpKind.slow: (weight: 16, duration: 10.0, label: 'Slow Ball'),
  PowerUpKind.multi: (weight: 18, duration: 0, label: 'Multi Ball'),
  PowerUpKind.fire: (weight: 12, duration: 8.0, label: 'Fireball'),
  PowerUpKind.life: (weight: 6, duration: 0, label: '+1 Life'),
  PowerUpKind.magnet: (weight: 9, duration: 10.0, label: 'Magnet'),
  PowerUpKind.laser: (weight: 10, duration: 8.0, label: 'Laser'),
  PowerUpKind.hardfloor: (weight: 8, duration: 10.0, label: 'Hard Floor'),
  PowerUpKind.jackpot: (weight: 3, duration: 0, label: 'JACKPOT!'),
};

enum BrickSpecial { none, explosive, steel, regen }

/// Damage color ladder: hp 1..5 -> display palette index.
/// hp maps to color: 1 violet, 2 orange, 3 blue, 4 yellow, 5 green.
int colorIdForHp(int hp) => hp.clamp(1, 5);
