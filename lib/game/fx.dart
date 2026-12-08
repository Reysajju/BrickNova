import 'dart:math' as math;

import 'package:bricknova_engine/bricknova_engine.dart';
import 'package:flutter/material.dart';

import '../ui/theme.dart';

/// Transient visual effects: particles, combo popups, screen shake,
/// hit-stop, slow-mo drama. Pure data; drawn by [GamePainter].
class Fx {
  final List<Particle> particles = [];
  final List<ComboPopup> popups = [];
  final List<ScoreFloat> floats = [];
  double shake = 0;
  double hitStop = 0; // seconds remaining
  double timeScale = 1.0; // drama slow-mo
  double dramaToneTimer = 0;
  bool reduceEffects = false;

  void onEvent(WorldEvent e, World w, void Function(String) sfx) {
    switch (e.type) {
      case 'brick_destroyed':
        _burst(e.x, e.y, AppTheme.brickColor(
            w.spec.paletteId, e.value > 0 ? e.value : 1),
            reduceEffects ? 2 : 6);
        break;
      case 'brick_chipped':
        _burst(e.x, e.y, AppTheme.neonViolet, reduceEffects ? 1 : 2);
        break;
      case 'explosion':
        _burst(e.x, e.y, AppTheme.neonAmber, reduceEffects ? 8 : 26);
        shake = math.min(shake + 6, 14);
        hitStop = 0.04;
        sfx('explosion');
        break;
      case 'powerup_collected':
        _burst(e.x, e.y, AppTheme.neonGreen, reduceEffects ? 4 : 12);
        sfx('powerup');
        break;
      case 'jackpot':
        _burst(e.x, e.y, AppTheme.neonAmber, reduceEffects ? 10 : 40);
        shake = math.min(shake + 8, 16);
        sfx('jackpot');
        break;
      case 'mercy':
        _burst(e.x, e.y, AppTheme.neonGreen, reduceEffects ? 4 : 10);
        break;
      case 'combo':
        popups.add(ComboPopup('x${e.value}',
            Offset(e.x, e.y), AppTheme.neonCyan));
        sfx('combo');
        break;
      case 'life_lost':
        shake = math.min(shake + 10, 16);
        sfx('life_lost');
        break;
      case 'ball_lost':
        _burst(e.x, e.y, AppTheme.neonPink, reduceEffects ? 3 : 8);
        break;
      case 'paddle_hit':
        sfx('paddle');
        break;
      case 'launch':
        sfx('launch');
        break;
      case 'hardfloor_bounce':
        _burst(e.x, e.y, AppTheme.neonCyan, reduceEffects ? 3 : 8);
        sfx('hardfloor');
        break;
      case 'laser_fire':
        sfx('laser');
        break;
      case 'drama_start':
        timeScale = 0.55;
        sfx('combo');
        break;
      case 'win':
      case 'lose':
        break;
    }
  }

  void brickBlip(int combo) {
    // Combo ladder: each consecutive hit raises the pitch one step
    // (spec 10.2).
    // handled by game screen via play('brick', rate)
  }

  void _burst(double x, double y, Color color, int n) {
    final rnd = math.Random();
    for (var i = 0; i < n; i++) {
      final a = rnd.nextDouble() * math.pi * 2;
      final sp = 40 + rnd.nextDouble() * 130;
      particles.add(Particle(
        x,
        y,
        math.cos(a) * sp,
        math.sin(a) * sp - 40,
        0.4 + rnd.nextDouble() * 0.4,
        color,
        1.2 + rnd.nextDouble() * 1.8,
      ));
    }
  }

  void addFloat(String text, Offset at) =>
      floats.add(ScoreFloat(text, at));

  void celebrateWin() {
    final rnd = math.Random();
    for (var i = 0; i < (reduceEffects ? 24 : 80); i++) {
      final a = rnd.nextDouble() * math.pi * 2;
      final sp = 60 + rnd.nextDouble() * 260;
      particles.add(Particle(
        fieldW / 2,
        fieldH * 0.4,
        math.cos(a) * sp,
        math.sin(a) * sp - 60,
        0.8 + rnd.nextDouble() * 0.8,
        AppTheme.hpPalettes[i % 6][i % 5],
        2 + rnd.nextDouble() * 2.5,
      ));
    }
  }

  void tick(double dt) {
    if (hitStop > 0) hitStop -= dt;
    shake = math.max(0, shake - dt * 30);
    if (timeScale < 1.0) timeScale = math.min(1.0, timeScale + dt * 0.5);
    for (var i = particles.length - 1; i >= 0; i--) {
      final p = particles[i];
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.vy += 240 * dt;
      p.life -= dt;
      if (p.life <= 0) particles.removeAt(i);
    }
    for (var i = popups.length - 1; i >= 0; i--) {
      popups[i].life -= dt;
      popups[i].offset += Offset(0, -30 * dt);
      if (popups[i].life <= 0) popups.removeAt(i);
    }
    for (var i = floats.length - 1; i >= 0; i--) {
      floats[i].life -= dt;
      floats[i].offset += Offset(0, -20 * dt);
      if (floats[i].life <= 0) floats.removeAt(i);
    }
    if (particles.length > (reduceEffects ? 80 : 400)) {
      particles.removeRange(0, particles.length - (reduceEffects ? 80 : 400));
    }
  }
}

class Particle {
  double x, y, vx, vy, life;
  final Color color;
  final double size;
  Particle(this.x, this.y, this.vx, this.vy, this.life, this.color, this.size);
}

class ComboPopup {
  final String text;
  Offset offset;
  double life = 0.9;
  final Color color;
  ComboPopup(this.text, this.offset, this.color);
}

class ScoreFloat {
  final String text;
  Offset offset;
  double life = 1.1;
  ScoreFloat(this.text, this.offset);
}
