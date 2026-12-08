/// The game world - pure-Dart, deterministic, fixed-timestep simulation.
/// The Flutter UI and the headless bot simulator both drive THIS code.
library;

import 'brick_grid.dart';
import 'constants.dart';
import 'level.dart';
import 'powerups.dart';
import 'level_validator.dart';

enum GamePhase { serve, playing, win, lose }

class Ball {
  double x, y, vx, vy;
  bool held; // stuck to paddle (serve or magnet)
  Ball(this.x, this.y, this.vx, this.vy, {this.held = false});
}

class PowerUpDrop {
  final PowerUpKind kind;
  double x, y;
  PowerUpDrop(this.kind, this.x, this.y);
}

class LaserBolt {
  double x, y;
  LaserBolt(this.x, this.y);
}

class WorldEvent {
  final String type; // see event names below
  final double x, y;
  final int value;
  final PowerUpKind? kind;
  WorldEvent(this.type, this.x, this.y, {this.value = 0, this.kind});
  // events: brick_destroyed, brick_chipped, explosion, powerup_drop,
  // powerup_collected, jackpot, life_lost, ball_lost, paddle_hit, launch,
  // win, lose, combo, hardfloor_bounce, laser_fire, drama_start, mercy
}

class LevelResult {
  final bool win;
  final int livesLeft;
  final int livesMax;
  final double clearFraction;
  final double durationS;
  final int paddleMisses;
  final int comboMax;
  final bool quit;
  const LevelResult({
    required this.win,
    required this.livesLeft,
    required this.livesMax,
    required this.clearFraction,
    required this.durationS,
    required this.paddleMisses,
    required this.comboMax,
    this.quit = false,
  });
}

class World {
  final LevelSpec spec;
  final BrickGrid grid;

  GamePhase phase = GamePhase.serve;
  final List<Ball> balls = [];
  final List<PowerUpDrop> drops = [];
  final List<LaserBolt> lasers = [];
  final List<WorldEvent> events = [];

  double paddleX = fieldW / 2; // center
  double paddleTargetX = fieldW / 2;
  double get paddleWidth =>
      fieldW * spec.paddleWidth * (wideT > 0 ? 1.45 : 1.0);

  int lives;
  int livesMax;
  int score = 0;
  int combo = 0;
  int comboMax = 0;

  // Effect timers (seconds remaining, 0 = inactive).
  double wideT = 0, slowT = 0, fireT = 0, magnetT = 0, laserT = 0;
  double hardFloorT = 0;
  int hardFloorBouncesLeft = 0;
  double _laserCooldown = 0;

  // Mercy mechanic (spec 9): once per level, last life, >= 85% cleared.
  bool mercyUsed = false;
  bool mercyPending = false;

  // Drama flag when the final bricks remain (UI may slow time + rising tone).
  bool dramaActive = false;

  double elapsed = 0;
  int paddleMisses = 0;
  bool _dramaFired = false;
  double _sinceLastDestroy = 0; // anti-stall: no brick destroyed for too long

  static const double baseDropRate = 0.13; // per brick-hit event
  static const double dropFallSpeed = 170;
  static const double laserSpeed = 900;

  World(this.spec, this.grid, {int lives = 3})
      : lives = lives,
        livesMax = lives {
    _serve();
  }

  factory World.fromSpec(LevelSpec spec, {int lives = 3}) {
    final level = LevelValidator.generateValid(spec.family, spec.seed);
    return World(spec, level.grid, lives: lives);
  }

  double get ballSpeed => spec.ballSpeed * (slowT > 0 ? 0.65 : 1.0);

  // ------------------------------------------------------------ lifecycle

  void _serve() {
    balls.clear();
    drops.clear();
    lasers.clear();
    balls.add(Ball(paddleX, paddleY - paddleHeight - ballRadius, 0, 0,
        held: true));
    phase = GamePhase.serve;
  }

  /// Tap / launch button: release held balls (serve or magnet catch).
  void launch() {
    var released = false;
    for (final b in balls) {
      if (!b.held) continue;
      b.held = false;
      final angle = (paddleTargetX / fieldW - 0.5) * 0.6; // slight aim
      final s = ballSpeed;
      b.vx = s * _sin(angle);
      b.vy = -s * _cos(angle);
      released = true;
    }
    if (released) {
      combo = 0;
      events.add(WorldEvent('launch', paddleX, paddleY));
      if (phase == GamePhase.serve) phase = GamePhase.playing;
    }
  }

  /// Drag input: paddle follows finger x with slight smoothing.
  void setPaddleTarget(double x) => paddleTargetX = x.clamp(0.0, fieldW);

  // ---------------------------------------------------------------- update

  void update(double dt) {
    if (phase == GamePhase.win || phase == GamePhase.lose) return;
    elapsed += dt;
    _sinceLastDestroy += dt;
    _tickTimers(dt);

    // Anti-stall: if nothing was destroyed for 8 s the ball is probably
    // bouncing straight up-and-down between ceiling and paddle - nudge a
    // minimum horizontal component so play always progresses.
    if (_sinceLastDestroy > 8) {
      for (final b in balls) {
        if (b.held) continue;
        final s = _mag(b.vx, b.vy);
        if (b.vx.abs() < 0.25 * s) {
          final sign = b.vx == 0 ? (grid.idx(0, 0) & 1 == 0 ? 1 : -1) : b.vx.sign;
          b.vx = sign * 0.25 * s;
          b.vy = sign * b.vy.sign * _sqrt((s * s - b.vx * b.vx).abs());
        }
      }
      _sinceLastDestroy = 4; // keep nudging every 4 s until a hit happens
    }

    // Paddle smoothing toward target.
    const smooth = 18.0;
    paddleX += (paddleTargetX - paddleX) *
        (smooth * dt).clamp(0.0, 1.0);

    grid.tick(dt); // regen bricks

    _updateBalls(dt);
    _updateDrops(dt);
    _updateLasers(dt);

    // Drama: final 4% of hp left and ball in play.
    if (!_dramaFired &&
        grid.totalHp > 0 &&
        grid.clearFraction >= 0.96 &&
        phase == GamePhase.playing) {
      _dramaFired = true;
      dramaActive = true;
      events.add(WorldEvent('drama_start', fieldW / 2, fieldH / 2));
    }

    if ((grid.cleared || grid.clearFraction >= clearThreshold) &&
        phase == GamePhase.playing) {
      grid.clearAllRemaining(); // sweep the stragglers away
      phase = GamePhase.win;
      events.add(WorldEvent('win', fieldW / 2, fieldH / 2));
    }
  }

  void _tickTimers(double dt) {
    if (wideT > 0) wideT -= dt;
    if (slowT > 0) slowT -= dt;
    if (fireT > 0) fireT -= dt;
    if (magnetT > 0) magnetT -= dt;
    if (laserT > 0) {
      laserT -= dt;
      _laserCooldown -= dt;
      if (_laserCooldown <= 0 && phase == GamePhase.playing) {
        _laserCooldown = 0.35;
        lasers.add(LaserBolt(paddleX - paddleWidth * 0.42, paddleY - 6));
        lasers.add(LaserBolt(paddleX + paddleWidth * 0.42, paddleY - 6));
        events.add(WorldEvent('laser_fire', paddleX, paddleY));
      }
    }
    if (hardFloorT > 0) hardFloorT -= dt;
  }

  void _updateBalls(double dt) {
    final s = ballSpeed;
    for (var bi = balls.length - 1; bi >= 0; bi--) {
      final b = balls[bi];
      if (b.held) {
        b.x = paddleX;
        b.y = paddleY - paddleHeight - ballRadius;
        continue;
      }

      // Renormalize speed (constant-speed ball, spec 3.2).
      final mag = _mag(b.vx, b.vy);
      if (mag > 0) {
        b.vx = b.vx / mag * s;
        b.vy = b.vy / mag * s;
      }

      // Substep so travel per step is < half a cell (no tunneling).
      final dist = s * dt;
      final steps = (dist / (cellSize * 0.5)).ceil().clamp(1, 24);
      final stepDt = dt / steps;
      var dead = false;
      for (var step = 0; step < steps && !dead; step++) {
        final px = b.x, py = b.y;
        b.x += b.vx * stepDt;
        b.y += b.vy * stepDt;

        // Walls.
        if (b.x < ballRadius) {
          b.x = ballRadius;
          b.vx = b.vx.abs();
        } else if (b.x > fieldW - ballRadius) {
          b.x = fieldW - ballRadius;
          b.vx = -b.vx.abs();
        }
        if (b.y < ballRadius) {
          b.y = ballRadius;
          b.vy = b.vy.abs();
        }

        // Brick grid collision by cell lookup.
        if (b.y < gridBottom + cellSize) {
          final gx = (b.x / cellSize).floor();
          final gy = ((b.y - gridTop) / cellSize).floor();
          if (grid.filled(gx, gy)) {
            // Destroyed bricks cannot bounce the ball: the ball plows
            // through what it destroys. Bricks that SURVIVE the hit (steel,
            // tough multi-hp cells) reflect it - unless it is a fireball.
            final survived = _onBrickHit(b, px, py, gx, gy);
            if (survived && fireT <= 0) break; // bounce off a survivor
            // else: keep moving through the cleared corridor
          }
        }

        // Paddle.
        if (b.vy > 0 &&
            b.y + ballRadius >= paddleY &&
            b.y - ballRadius < paddleY + paddleHeight &&
            (b.x - paddleX).abs() < paddleWidth / 2 + ballRadius) {
          _onPaddleHit(b);
        }

        // Hard floor (energy barrier).
        if (b.vy > 0 && b.y > fieldH - 26 && hardFloorT > 0) {
          if (hardFloorBouncesLeft > 0) {
            b.y = fieldH - 26;
            b.vy = -b.vy.abs();
            hardFloorBouncesLeft--;
            events.add(WorldEvent('hardfloor_bounce', b.x, fieldH - 26));
          }
        }

        // Lost below the field.
        if (b.y > fieldH + 30) {
          balls.removeAt(bi);
          events.add(WorldEvent('ball_lost', b.x, fieldH));
          if (balls.isEmpty) _onAllBallsLost();
          dead = true;
        }
      }
      if (dead) continue;
      _antiStuck(b);
    }
  }

  /// Damage the hit area; returns true if the center cell SURVIVED (the
  /// caller bounces the ball off survivors, plows through destroyed cells).
  bool _onBrickHit(Ball b, double px, double py, int gx, int gy) {
    // Area damage by the level's hit radius.
    final hitEvents = <GridEvent>[];
    grid.damageArea(gx, gy, spec.hitRadius, hitEvents);
    var destroyed = 0;
    for (final e in hitEvents) {
      if (e.kind == 1) {
        destroyed++;
        events.add(WorldEvent('brick_destroyed',
            e.x * cellSize + cellSize / 2, gridTop + e.y * cellSize,
            value: grid.hp0[grid.idx(e.x, e.y)]));
      } else if (e.kind == 2) {
        events.add(
            WorldEvent('explosion', e.x * cellSize, gridTop + e.y * cellSize));
      } else {
        events.add(WorldEvent('brick_chipped',
            e.x * cellSize + cellSize / 2, gridTop + e.y * cellSize,
            value: e.data));
      }
    }
    if (destroyed > 0) {
      _sinceLastDestroy = 0;
      combo += destroyed;
      if (combo > comboMax) comboMax = combo;
      score += destroyed * 10 * (1 + (combo ~/ 5) * 0.5).clamp(0, 10).toInt();
      if (combo >= 5 && combo % 5 == 0) {
        events.add(WorldEvent('combo', fieldW / 2, gridBottom + 80,
            value: combo));
      }
      // Mercy drop (once per level, spec 9).
      if (mercyPending && destroyed > 0) {
        mercyPending = false;
        _spawnDrop(_randomHelpfulKind(), b.x, b.y);
        events.add(WorldEvent('mercy', b.x, b.y));
      } else if (_dropRng()) {
        _spawnDrop(null, b.x, b.y);
      }
    }
    // Reflect on the axis of entry only when the center brick survived.
    final survived = grid.filled(gx, gy);
    if (survived && fireT <= 0) {
      final pgx = (px / cellSize).floor();
      final pgy = ((py - gridTop) / cellSize).floor();
      if (pgy != gy) {
        b.vy = -b.vy;
      } else if (pgx != gx) {
        b.vx = -b.vx;
      } else {
        b.vy = -b.vy; // entered same cell (edge case): reflect vertically
      }
      b.y = py;
      b.x = px;
    }
    return survived;
  }

  void _onPaddleHit(Ball b) {
    final offset =
        ((b.x - paddleX) / (paddleWidth / 2)).clamp(-1.0, 1.0);
    final angle = offset * maxBounceAngleDeg * 3.141592653589793 / 180;
    final s = ballSpeed;
    b.vx = s * _sin(angle);
    b.vy = -s * _cos(angle);
    b.y = paddleY - ballRadius - 0.1;
    combo = 0; // combo ladder resets on paddle touch
    events.add(WorldEvent('paddle_hit', b.x, paddleY));
    if (magnetT > 0) {
      b.held = true;
    }
  }

  void _onAllBallsLost() {
    lives--;
    paddleMisses++;
    events.add(WorldEvent('life_lost', fieldW / 2, fieldH / 2));
    // Mercy: now playing on the last remaining life and nearly cleared ->
    // the next destroyed brick drops a helpful power-up (once per level).
    if (lives == 1 && !mercyUsed && grid.clearFraction >= mercyClearThreshold) {
      mercyUsed = true;
      mercyPending = true;
      events.add(WorldEvent('mercy', fieldW / 2, fieldH / 2));
    }
    if (lives <= 0) {
      phase = GamePhase.lose;
      events.add(WorldEvent('lose', fieldW / 2, fieldH / 2));
    } else {
      _serve();
    }
  }

  void _updateDrops(double dt) {
    for (var i = drops.length - 1; i >= 0; i--) {
      final d = drops[i];
      d.y += dropFallSpeed * dt;
      if (d.y > fieldH + 20) {
        drops.removeAt(i);
        continue;
      }
      if (d.y + 10 > paddleY &&
          d.y < paddleY + paddleHeight + 6 &&
          (d.x - paddleX).abs() < paddleWidth / 2 + 12) {
        drops.removeAt(i);
        _collect(d.kind, d.x, d.y);
      }
    }
  }

  void _updateLasers(double dt) {
    for (var i = lasers.length - 1; i >= 0; i--) {
      final l = lasers[i];
      l.y -= laserSpeed * dt;
      if (l.y < gridTop - 10) {
        lasers.removeAt(i);
        continue;
      }
      final gx = (l.x / cellSize).floor();
      final gy = ((l.y - gridTop) / cellSize).floor();
      if (grid.filled(gx, gy)) {
        final hitEvents = <GridEvent>[];
        grid.damageArea(gx, gy, 1, hitEvents);
        if (hitEvents.isNotEmpty) {
          if (hitEvents[0].kind == 1) {
            score += 10;
          }
          events.add(WorldEvent('brick_destroyed',
              gx * cellSize + cellSize / 2, gridTop + gy * cellSize,
              value: grid.hp0[grid.idx(gx, gy)]));
        }
        lasers.removeAt(i);
      }
    }
  }

  // ------------------------------------------------------------- powerups

  void _spawnDrop(PowerUpKind? forced, double x, double y) {
    final kind = forced ?? _weightedKind();
    drops.add(PowerUpDrop(kind, x, y));
    events.add(WorldEvent('powerup_drop', x, y, kind: kind));
  }

  void _collect(PowerUpKind kind, double x, double y) {
    if (kind == PowerUpKind.jackpot) {
      // Variable reward: 2-3 random effects at once, big visual.
      final n = 2 + (_jr() < 0.5 ? 0 : 1);
      final pool = PowerUpKind.values.where((k) => k != kind).toList();
      for (var i = 0; i < n; i++) {
        final pick = pool[_jnext(pool.length)];
        _applyEffect(pick);
        events.add(WorldEvent('powerup_collected', x, y, kind: pick));
      }
      score += 500;
      events.add(WorldEvent('jackpot', x, y));
      return;
    }
    _applyEffect(kind);
    events.add(WorldEvent('powerup_collected', x, y, kind: kind));
  }

  void _applyEffect(PowerUpKind kind) {
    final dur = powerUpMeta[kind]!.duration;
    switch (kind) {
      case PowerUpKind.wide:
        wideT = dur;
        break;
      case PowerUpKind.slow:
        slowT = dur;
        break;
      case PowerUpKind.multi:
        // Split every live ball into 3 (cap total balls).
        final src = List<Ball>.from(balls);
        for (final b in src) {
          if (b.held) continue;
          for (var k = 0; k < 2 && balls.length < 9; k++) {
            final a = _angleOf(b) + (k == 0 ? -0.45 : 0.45);
            final s = ballSpeed;
            balls.add(Ball(
                b.x, b.y, s * _sin(a), s * _cos(a) * -1));
          }
        }
        break;
      case PowerUpKind.fire:
        fireT = dur;
        break;
      case PowerUpKind.life:
        lives = (lives + 1).clamp(0, 99);
        break;
      case PowerUpKind.magnet:
        magnetT = dur;
        break;
      case PowerUpKind.laser:
        laserT = dur;
        _laserCooldown = 0;
        break;
      case PowerUpKind.hardfloor:
        hardFloorT = dur;
        hardFloorBouncesLeft = hardFloorBounces;
        break;
      case PowerUpKind.jackpot:
        break; // handled in _collect
    }
  }

  PowerUpKind _weightedKind() {
    var total = 0.0;
    for (final m in powerUpMeta.values) {
      total += m.weight;
    }
    var r = _jr() * total;
    for (final e in powerUpMeta.entries) {
      r -= e.value.weight;
      if (r <= 0) return e.key;
    }
    return PowerUpKind.wide;
  }

  PowerUpKind _randomHelpfulKind() {
    // Mercy drops only helpful kinds (no jackpot noise).
    const helpful = [
      PowerUpKind.wide,
      PowerUpKind.slow,
      PowerUpKind.multi,
      PowerUpKind.life,
      PowerUpKind.hardfloor,
    ];
    return helpful[_jnext(helpful.length)];
  }

  // ---------------------------------------------------------------- result

  LevelResult result({bool quit = false}) => LevelResult(
        win: phase == GamePhase.win,
        livesLeft: lives.clamp(0, livesMax),
        livesMax: livesMax,
        clearFraction: grid.clearFraction,
        durationS: elapsed,
        paddleMisses: paddleMisses,
        comboMax: comboMax,
        quit: quit,
      );

  // ------------------------------------------------------ bot prediction

  /// Predict where the ball will land at paddle height, bouncing off side
  /// walls (used by the bot; ignores bricks - they are all above).
  double predictLandingX() {
    for (final b in balls) {
      if (b.held || b.vy <= 0) continue;
      var x = b.x, y = b.y;
      final vx = b.vx, vy = b.vy;
      final t = (paddleY - y) / vy;
      x = x + vx * t;
      // Reflect into [0, fieldW] (fold).
      final w = fieldW;
      var m = x % (2 * w);
      if (m < 0) m += 2 * w;
      return m > w ? 2 * w - m : m;
    }
    return -1; // no falling ball
  }

  // -------------------------------------------------- test / QA support
  // Direct hooks for the test suite and QA tooling. Not used by the UI.

  void spawnDropForTest(PowerUpKind kind, double x, double y) =>
      _spawnDrop(kind, x, y);

  /// Spawn a power-up drop (used for the churn-rescue starter power-up and
  /// by the test suite).
  void spawnDrop(PowerUpKind kind) =>
      _spawnDrop(kind, paddleX, paddleY - 24);

  /// Rewarded-ad revive: continue the same level with one ball (spec 11:
  /// the player always chooses this; never forced).
  void reviveForAd() {
    if (phase != GamePhase.lose) return;
    lives = 1;
    _serve();
  }

  void updateForTest(double seconds) {
    // Integer frame count so float drift cannot add an extra frame.
    final n = (seconds * 60).round();
    const dt = 1 / 60;
    for (var i = 0;
        i < n && phase != GamePhase.win && phase != GamePhase.lose;
        i++) {
      update(dt);
    }
  }

  void setLivesForTest(int v) => lives = v;

  void onAllBallsLostForTest() => _onAllBallsLost();

  // ------------------------------------------------------- rng utilities
  // Note: gameplay RNG uses a fixed-seed stream so a level replays the same
  // for equal player input (helps QA); bot uses only public API.

  final _dropRngState = [7717, 3049, 4999];
  bool _dropRng() {
    _dropRngState[0] = (_dropRngState[0] * 1103515245 + 12345) & 0x7FFFFFFF;
    final r = _dropRngState[0] / 0x7FFFFFFF;
    final p = baseDropRate * spec.powerupRate;
    return r < p;
  }

  double _jr() {
    _dropRngState[1] = (_dropRngState[1] * 1103515245 + 12345) & 0x7FFFFFFF;
    return _dropRngState[1] / 0x7FFFFFFF;
  }

  int _jnext(int max) {
    _dropRngState[2] = (_dropRngState[2] * 1103515245 + 12345) & 0x7FFFFFFF;
    return (_dropRngState[2] / 0x7FFFFFFF * max).floor().clamp(0, max - 1);
  }

  double _angleOf(Ball b) {
    final m = _mag(b.vx, b.vy);
    if (m == 0) return -1.5707963267948966;
    var a = _acos((b.vy / m).clamp(-1.0, 1.0)); // angle from +y axis
    return b.vx >= 0 ? a : -a;
  }

  void _antiStuck(Ball b) {
    final s = _mag(b.vx, b.vy);
    if (s == 0) return;
    if (b.vy.abs() < minVerticalFraction * s) {
      final sign = b.vy == 0 ? (b.vx >= 0 ? 1 : 1) : b.vy.sign;
      b.vy = sign * minVerticalFraction * s;
      final vxMax = _sqrt(s * s - b.vy * b.vy);
      b.vx = b.vx.sign * vxMax.clamp(0.0, vxMax);
    }
  }
}

// ---- math shims (no dart:math to keep the engine dependency-free) --------
double _mag(double x, double y) => _sqrt(x * x + y * y);

double _sqrt(double v) {
  if (v <= 0) return 0;
  var x = v;
  for (var i = 0; i < 24; i++) {
    x = 0.5 * (x + v / x);
  }
  return x;
}

double _sin(double v) {
  final pi2 = 6.283185307179586;
  var t = v % pi2;
  if (t < 0) t += pi2;
  if (t > 3.141592653589793) t -= pi2;
  final t2 = t * t;
  return t *
      (1 -
          t2 / 6 *
              (1 -
                  t2 / 20 *
                      (1 - t2 / 42 * (1 - t2 / 72 * (1 - t2 / 110)))));
}

double _cos(double v) => _sin(v + 1.5707963267948966);

double _acos(double v) {
  // Newton on cos; v in [-1, 1].
  var x = 1.0 - v * 0.5;
  for (var i = 0; i < 30; i++) {
    final c = _cos(x);
    final d = -_sin(x);
    if (d.abs() < 1e-10) break;
    x -= (c - v) / d;
  }
  return x;
}
