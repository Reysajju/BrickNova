import 'package:flutter/material.dart';

import '../game/game_settings.dart';
import '../game/game_session.dart';
import '../ui/theme.dart';

/// Sound / vibration / reduce-effects toggles + privacy link (spec 10
/// accessibility, M8 of the build order).
class SettingsScreen extends StatefulWidget {
  final GameSession? session;

  const SettingsScreen({super.key, this.session});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late GameSettings s;

  @override
  void initState() {
    super.initState();
    s = widget.session?.state.settings ?? GameSettings.defaults();
  }

  void _onChange(GameSettings next) {
    setState(() => s = next);
    widget.session?.updateSettings(next);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        backgroundColor: AppTheme.bg,
        title: Text('OPTIONS', style: AppTheme.pixelText(14)),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _toggle('SOUND', s.sound,
              (v) => _onChange(GameSettings(
                  sound: v, vibration: s.vibration,
                  reduceEffects: s.reduceEffects))),
          _toggle('VIBRATION', s.vibration,
              (v) => _onChange(GameSettings(
                  sound: s.sound, vibration: v,
                  reduceEffects: s.reduceEffects))),
          _toggle('REDUCE EFFECTS', s.reduceEffects,
              (v) => _onChange(GameSettings(
                  sound: s.sound, vibration: s.vibration,
                  reduceEffects: v))),
          const SizedBox(height: 12),
          Text(
            'Reduce Effects turns off screen shake and heavy\n'
            'particles - great for low-end phones.',
            style: AppTheme.pixelText(7, color: AppTheme.neonViolet),
          ),
          const SizedBox(height: 24),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined,
                color: AppTheme.neonCyan),
            title: Text('PRIVACY POLICY', style: AppTheme.pixelText(9)),
            onTap: () {
              // TODO: replace with your published privacy policy URL
              // before Play Store submission (required with ads + analytics).
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text(
                      'Add your privacy policy URL before publishing')));
            },
          ),
          const SizedBox(height: 8),
          Text(
            'BrickNova adapts to your skill automatically:\n'
            'levels, ball speed, paddle size and power-up\n'
            'drops are tuned live by the game itself.',
            textAlign: TextAlign.center,
            style: AppTheme.pixelText(7),
          ),
        ],
      ),
    );
  }

  Widget _toggle(String label, bool value, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppTheme.pixelText(11))),
          Switch(
            value: value,
            activeThumbColor: AppTheme.neonCyan,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
