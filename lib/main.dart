import 'dart:async';

import 'package:bricknova_engine/bricknova_engine.dart';
import 'package:flutter/material.dart';

import 'game/game_session.dart';
import 'services/ads_service.dart';
import 'services/analytics_service.dart';
import 'services/sfx.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session = GameSession(analytics: await AnalyticsService.create());
  final ads = AdsService();
  final sfx = Sfx();
  // Everything best-effort: ads/analytics/storage failures never block
  // the game (QA checklist: works offline, never crashes).
  await session.load();
  sfx.enabled = session.state.settings.sound;
  unawaited(ads.init().then((_) {
    ads.prepareInterstitial();
    ads.prepareRewarded();
  }));
  session.analytics.send(TelemetryEvent.sessionStart());

  runApp(BrickNovaApp(session: session, sfx: sfx, ads: ads));
}

class BrickNovaApp extends StatelessWidget {
  final GameSession session;
  final SfxService sfx;
  final AdsService ads;

  const BrickNovaApp({
    super.key,
    required this.session,
    required this.sfx,
    required this.ads,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BrickNova',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.theme,
      home: HomeScreen(session: session, sfx: sfx, ads: ads),
    );
  }
}
