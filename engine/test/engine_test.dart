import 'package:bricknova_engine/bricknova_engine.dart';
import 'package:test/test.dart';

void main() {
  group('Rng', () {
    test('deterministic for the same seed', () {
      final a = Rng(123), b = Rng(123);
      for (var i = 0; i < 100; i++) {
        expect(a.nextDouble(), b.nextDouble());
      }
    });
  });

  group('Level generator', () {
    test('same seed => identical grid', () {
      final a = LevelGenerator.generate(FamilyId.nova, 777);
      final b = LevelGenerator.generate(FamilyId.nova, 777);
      expect(a.grid.hp, equals(b.grid.hp));
      expect(a.spec.ballSpeed, b.spec.ballSpeed);
    });

    test('100 consecutive validated levels pass (QA checklist)', () {
      for (var i = 0; i < 100; i++) {
        final family = FamilyId.values[i % FamilyId.values.length];
        final level = LevelValidator.generateValid(family, 1000 + i * 31);
        final v = LevelValidator.validate(level);
        expect(v.ok, isTrue,
            reason: 'level $i (${family.name}): ${v.errors.join("; ")}');
        expect(level.grid.brickCount, greaterThan(0));
      }
    });

    test('density lands inside family range', () {
      for (var i = 0; i < 20; i++) {
        final level =
            LevelValidator.generateValid(FamilyId.nova, 500 + i * 97);
        final f = familySpec(FamilyId.nova);
        expect(level.density,
            inInclusiveRange(f.densityMin * 0.92, f.densityMax * 1.08));
      }
    });
  });

  group('World physics', () {
    test('ball bounces off walls and never leaves the field', () {
      final w = makeWorld(FamilyId.sahra);
      w.launch();
      w.balls[0].held = false;
      w.balls[0].x = fieldW - 2;
      w.balls[0].vx = 300;
      w.balls[0].vy = -300;
      for (var i = 0; i < 600; i++) {
        w.update(1 / 60);
        for (final b in w.balls) {
          expect(b.x, inInclusiveRange(0, fieldW));
        }
        if (w.phase == GamePhase.win || w.phase == GamePhase.lose) break;
      }
    });

    test('anti-stuck: minimum vertical component enforced', () {
      final w = makeWorld(FamilyId.sahra);
      w.launch();
      w.balls[0].held = false;
      w.balls[0].vx = 500;
      w.balls[0].vy = 0.01;
      w.update(1 / 60);
      final b = w.balls[0];
      expect(b.vy.abs(), greaterThanOrEqualTo(0.2 * w.ballSpeed - 1));
    });

    test('multiball splits and losing all balls costs one life', () {
      final w = makeWorld(FamilyId.sahra);
      w.launch();
      final before = w.lives;
      w.spawnDropForTest(PowerUpKind.multi, fieldW / 2, paddleY - 5);
      w.updateForTest(1.0);
      expect(w.balls.length, greaterThanOrEqualTo(3));
      // Kill every ball below the floor.
      for (final b in w.balls) {
        b.y = fieldH + 100;
        b.vy = 200;
      }
      w.updateForTest(0.5);
      expect(w.lives, before - 1);
      expect(w.phase, anyOf(GamePhase.serve, GamePhase.lose));
    });

    test('hard floor bounces the ball back up', () {
      final w = makeWorld(FamilyId.sahra);
      w.launch();
      w.balls[0].held = false;
      w.spawnDropForTest(PowerUpKind.hardfloor, fieldW / 2, paddleY - 5);
      w.updateForTest(0.5);
      w.balls[0].x = 100;
      w.balls[0].y = fieldH - 40;
      w.balls[0].vx = 0;
      w.balls[0].vy = 400;
      final bouncesBefore = w.hardFloorBouncesLeft;
      w.updateForTest(0.05);
      expect(w.hardFloorBouncesLeft, bouncesBefore - 1);
      expect(w.balls[0].vy, lessThan(0));
    });

    test('fireball pierces instead of reflecting', () {
      final w = makeWorld(FamilyId.nova);
      w.launch();
      w.spawnDropForTest(PowerUpKind.fire, fieldW / 2, paddleY - 5);
      w.updateForTest(0.5);
      w.balls[0].held = false;
      w.balls[0].x = 270;
      w.balls[0].y = gridTop + 3 * cellSize;
      w.balls[0].vx = 0;
      w.balls[0].vy = -w.ballSpeed; // straight up into the wall of bricks
      final vyBefore = w.balls[0].vy;
      w.updateForTest(0.1);
      expect(w.balls[0].vy, closeTo(vyBefore, 2));
    });

    test('mercy drop armed on last life when nearly cleared', () {
      final w = makeWorld(FamilyId.sahra);
      w.launch();
      // One life left after this ball is lost (i.e. playing the last life).
      w.setLivesForTest(2);
      w.grid.setClearFractionForTest(0.9);
      w.onAllBallsLostForTest();
      expect(w.mercyPending, isTrue);
      expect(w.lives, 1);
    });
  });

  group('Skill model', () {
    test('expected win probability is symmetric around L == S', () {
      final s = SkillModel();
      expect(s.expectedWin(1000), closeTo(0.5, 1e-9));
      expect(s.expectedWin(1400), closeTo(0.1, 0.01));
      expect(s.expectedWin(600), closeTo(0.9, 0.01));
    });

    test('partial credit: win with all lives scores 1.0, loss scales with '
        'clear fraction', () {
      expect(
          SkillModel.resultScore(
              win: true, livesLeft: 3, livesMax: 3, clearFraction: 1),
          closeTo(1.0, 1e-9));
      expect(
          SkillModel.resultScore(
              win: true, livesLeft: 0, livesMax: 3, clearFraction: 1),
          closeTo(0.7, 1e-9));
      expect(
          SkillModel.resultScore(
              win: false, livesLeft: 0, livesMax: 3, clearFraction: 0.5),
          closeTo(0.15, 1e-9));
    });

    test('skill rises after wins vs hard levels, drops after losses', () {
      final s = SkillModel();
      final before = s.s;
      s.update(1.0, s.expectedWin(1000)); // strong win vs even level
      expect(s.s, greaterThan(before));
      final after = s.s;
      s.update(0.0, s.expectedWin(1000));
      expect(s.s, lessThan(after));
    });

    test('K schedule: 48 first 10 levels, then 24, then 16', () {
      final s = SkillModel();
      s.update(1.0, 0.5); // level 0 -> K=48
      expect(s.s, 1024); // 1000 + 48 * 0.5
      s.levelsPlayed = 10;
      s.update(1.0, 0.5); // -> K=24
      expect(s.s, 1024 + 12);
      s.levelsPlayed = 40;
      s.update(1.0, 0.5); // -> K=16
      expect(s.s, 1024 + 12 + 8);
    });
  });

  group('Selector', () {
    test('pacing cycle targets (0.85, 0.80, 0.70, 0.55, 0.90)', () {
      final cfg = const RemoteConfigData();
      final selector = Selector(_miniPool(), cfg);
      final skill = SkillModel();
      final churn = ChurnState();
      expect(selector.targetWinP(1, skill, churn: churn), closeTo(0.85, 1e-9));
      expect(selector.targetWinP(2, skill, churn: churn), closeTo(0.80, 1e-9));
      expect(selector.targetWinP(3, skill, churn: churn), closeTo(0.70, 1e-9));
      expect(selector.targetWinP(4, skill, churn: churn), closeTo(0.55, 1e-9));
      expect(selector.targetWinP(5, skill, churn: churn), closeTo(0.90, 1e-9));
      expect(selector.targetWinP(6, skill, churn: churn), closeTo(0.85, 1e-9));
    });

    test('churn rescue raises target after 2 losses in a row', () {
      final cfg = const RemoteConfigData();
      final selector = Selector(_miniPool(), cfg);
      final skill = SkillModel(recent: [false, false]);
      final churn = ChurnState();
      final p = selector.targetWinP(4, skill, churn: churn);
      expect(p, closeTo(cfg.churnRescueP, 1e-9));
      expect(churn.active, isTrue);
    });

    test('picks levels near the target rating, no seed repeats', () {
      final cfg = const RemoteConfigData();
      final pool = _miniPool();
      final selector = Selector(pool, cfg);
      final rng = Rng(42);
      final skill = SkillModel(); // S = 1000
      final spec1 = selector.pick(1, skill.s, 0.75, rng);
      final l1 = pool.entries
          .firstWhere((e) => e.spec.seed == spec1.seed)
          .rating;
      // Target for p=0.75 at S=1000 is 1000 - 400*log10(3) ~ 809.
      expect(l1, inInclusiveRange(500, 1200));
      final spec2 = selector.pick(2, skill.s, 0.75, rng);
      expect(spec2.seed, isNot(spec1.seed));
    });

    test('no family repeats more than twice in a row', () {
      final cfg = const RemoteConfigData();
      final pool = LevelPool([
        for (var i = 0; i < 30; i++)
          PoolEntry(
              LevelSpec(
                  seed: i,
                  family: FamilyId.values[i % 5],
                  ballSpeed: 520,
                  paddleWidth: 0.2,
                  hitRadius: 2,
                  powerupRate: 1),
              800 + (i % 5) * 80),
      ]);
      final selector = Selector(pool, cfg);
      final rng = Rng(7);
      final fams = <FamilyId>[];
      for (var i = 1; i <= 25; i++) {
        fams.add(selector.pick(i, 1000, 0.75, rng).family);
      }
      for (var i = 2; i < fams.length; i++) {
        final triple = fams[i] == fams[i - 1] && fams[i] == fams[i - 2];
        expect(triple, isFalse, reason: 'family ${fams[i]} x3 at level $i');
      }
    });
  });

  group('Live assist', () {
    test('struggling player gets easier knobs within clamps', () {
      final cfg = const RemoteConfigData();
      final assist = LiveAssist(cfg);
      final skill =
          SkillModel(recent: [false, false, false, true, false, false]);
      final knobs = assist.adjust(skill, churnRescue: false);
      expect(knobs.paddleWidth, greaterThan(1.0));
      expect(knobs.powerupRate, greaterThan(1.0));
      expect(knobs.ballSpeed,
          inInclusiveRange(cfg.assistBallSpeedMin, cfg.assistBallSpeedMax));
      expect(knobs.paddleWidth,
          inInclusiveRange(cfg.assistPaddleWidthMin, cfg.assistPaddleWidthMax));
    });

    test('knobs move at most ~10% between consecutive levels', () {
      final cfg = const RemoteConfigData();
      final assist = LiveAssist(cfg);
      final struggling = SkillModel(recent: [false, false, false, false]);
      final before = assist.knobs.paddleWidth;
      assist.adjust(struggling, churnRescue: false);
      final after = assist.knobs.paddleWidth;
      expect((after - before).abs(), lessThanOrEqualTo(0.11));
    });
  });

  group('Rewards', () {
    test('daily ladder pays out in order and resets after day 7', () {
      final st = DailyState();
      var total = 0;
      for (var d = 0; d < 8; d++) {
        final r = Rewards.claimDaily(st, 19000 + d);
        expect(r, greaterThan(0));
        total += r;
      }
      expect(st.ladderDay, 1); // wrapped to day 2 of next cycle
      // Days 1-7: 100+150+200+250+300+400+777 = 2177, day 8 wraps to 100.
      expect(total, 2277);
    });

    test('double claim same day pays 0', () {
      final st = DailyState();
      expect(Rewards.claimDaily(st, 19000), greaterThan(0));
      expect(Rewards.claimDaily(st, 19000), 0);
    });

    test('daily challenge seed is deterministic per date', () {
      expect(Rewards.dailyChallengeSeed('2026-12-08'),
          Rewards.dailyChallengeSeed('2026-12-08'));
      expect(Rewards.dailyChallengeSeed('2026-12-08'),
          isNot(Rewards.dailyChallengeSeed('2026-12-09')));
    });
  });

  group('Bot', () {
    test('strong bot wins a sparse relief level quickly', () {
      final level = LevelValidator.generateValid(FamilyId.sahra, 4242);
      final res = BotPlayer(level.spec, botStrong).run(timeCapS: 120);
      expect(res.win, isTrue,
          reason: 'strong bot should clear a Sahra level');
      expect(res.durationS, lessThan(120));
    });

    test('weak bot loses more often than strong bot on fortress levels', () {
      final level = LevelValidator.generateValid(FamilyId.qila, 999);
      var weakWins = 0, strongWins = 0;
      for (var i = 0; i < 5; i++) {
        if (BotPlayer(level.spec, botWeak, ).run(timeCapS: 120).win) weakWins++;
        if (BotPlayer(level.spec, botStrong).run(timeCapS: 120).win) {
          strongWins++;
        }
      }
      expect(strongWins, greaterThanOrEqualTo(weakWins));
    });
  });

  group('Pool json roundtrip', () {
    test('encode/decode preserves ratings and specs', () {
      final pool = _miniPool();
      final decoded = LevelPool.fromJson(pool.encode());
      expect(decoded.entries.length, pool.entries.length);
      expect(decoded.entries.first.rating, pool.entries.first.rating);
      expect(decoded.entries.first.spec.seed, pool.entries.first.spec.seed);
    });
  });
}

World makeWorld(FamilyId family, {int seed = 42, int lives = 3}) {
  final level = LevelValidator.generateValid(family, seed);
  return World(level.spec, level.grid, lives: lives);
}

LevelPool _miniPool() => LevelPool([
      for (var i = 0; i < 25; i++)
        PoolEntry(
            LevelSpec(
                seed: 100 + i,
                family: FamilyId.values[i % 5],
                ballSpeed: 520,
                paddleWidth: 0.2,
                hitRadius: 2,
                powerupRate: 1,
                paletteId: i % 6),
            700 + i * 20),
    ]);
