import 'package:bricknova_engine/bricknova_engine.dart';
import 'package:flutter/material.dart';

import '../game/game_session.dart';
import '../ui/theme.dart';

/// Local leaderboard: best single-level scores on this device.
/// (Online leaderboards are intentionally not part of v1 - no backend.)
class LeaderboardScreen extends StatelessWidget {
  final GameSession? session;

  const LeaderboardScreen({super.key, this.session});

  @override
  Widget build(BuildContext context) {
    final entries = session?.leaderboard ?? const <LeaderboardEntry>[];
    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        backgroundColor: AppTheme.bg,
        title: Text('TOP SCORES', style: AppTheme.pixelText(14)),
        centerTitle: true,
      ),
      body: entries.isEmpty
          ? Center(
              child: Text('NO SCORES YET\nGO SMASH SOME BRICKS',
                  textAlign: TextAlign.center,
                  style: AppTheme.pixelText(9, color: AppTheme.neonViolet)),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final e = entries[i];
                final color = i == 0
                    ? AppTheme.neonAmber
                    : i == 1
                        ? AppTheme.neonCyan
                        : i == 2
                            ? AppTheme.neonPink
                            : AppTheme.text;
                return Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: AppTheme.bgPanel,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: color.withValues(alpha: 0.5)),
                  ),
                  child: Row(
                    children: [
                      Text('#${i + 1}', style: AppTheme.pixelText(10, color: color)),
                      const SizedBox(width: 16),
                      Expanded(
                          child: Text(e.name,
                              style: AppTheme.pixelText(9, color: color))),
                      Text('${e.score}',
                          style: AppTheme.pixelText(10, color: color)),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
