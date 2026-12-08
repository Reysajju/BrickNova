/// Accessibility + performance settings (spec 10: "Reduce effects" for
/// low-end phones; vibration and sound toggles).
class GameSettings {
  bool sound;
  bool vibration;
  bool reduceEffects;

  GameSettings({
    this.sound = true,
    this.vibration = true,
    this.reduceEffects = false,
  });

  factory GameSettings.defaults() => GameSettings();

  Map<String, dynamic> toJson() => {
        'sound': sound,
        'vibration': vibration,
        'reduceEffects': reduceEffects,
      };

  factory GameSettings.fromJson(Map<String, dynamic> j) => GameSettings(
        sound: j['sound'] as bool? ?? true,
        vibration: j['vibration'] as bool? ?? true,
        reduceEffects: j['reduceEffects'] as bool? ?? false,
      );
}
