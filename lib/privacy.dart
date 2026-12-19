import 'package:shared_preferences/shared_preferences.dart';

enum Accuracy { precise, balanced, saver }

/// Your location-sharing choices, kept on this phone.
class Privacy {
  static SharedPreferences? _p;

  static bool master = true;
  static Accuracy accuracy = Accuracy.balanced;
  static bool autoStop = true;
  static DateTime? pausedUntil;
  static final Set<String> _off = <String>{};

  static Future<void> load() async {
    final p = _p ??= await SharedPreferences.getInstance();
    master = p.getBool('priv_master') ?? true;
    autoStop = p.getBool('priv_autostop') ?? true;
    accuracy = Accuracy.values[(p.getInt('priv_accuracy') ?? 1).clamp(0, 2)];
    final until = p.getInt('priv_paused_until');
    pausedUntil =
        until == null ? null : DateTime.fromMillisecondsSinceEpoch(until);
    _off
      ..clear()
      ..addAll(p.getStringList('priv_off') ?? const <String>[]);
  }

  static Future<void> _save() async {
    final p = _p ??= await SharedPreferences.getInstance();
    await p.setBool('priv_master', master);
    await p.setBool('priv_autostop', autoStop);
    await p.setInt('priv_accuracy', accuracy.index);
    if (pausedUntil == null) {
      await p.remove('priv_paused_until');
    } else {
      await p.setInt('priv_paused_until', pausedUntil!.millisecondsSinceEpoch);
    }
    await p.setStringList('priv_off', _off.toList());
  }

  static bool get paused =>
      pausedUntil != null && DateTime.now().isBefore(pausedUntil!);

  static bool roomOn(String roomId) => !_off.contains(roomId);

  /// True when your location may be sent into this room right now.
  static bool canShare(String? roomId) =>
      master && !paused && (roomId == null || roomOn(roomId));

  static Future<void> setMaster(bool v) {
    master = v;
    if (v) pausedUntil = null;
    return _save();
  }

  static Future<void> setRoom(String roomId, bool on) {
    if (on) {
      _off.remove(roomId);
    } else {
      _off.add(roomId);
    }
    return _save();
  }

  static Future<void> setAccuracy(Accuracy a) {
    accuracy = a;
    return _save();
  }

  static Future<void> setAutoStop(bool v) {
    autoStop = v;
    return _save();
  }

  static Future<void> pauseForOneHour() {
    pausedUntil = DateTime.now().add(const Duration(hours: 1));
    return _save();
  }

  /// Sharing was switched on from inside a room: undo any block for it.
  static Future<void> enableFor(String? roomId) {
    master = true;
    pausedUntil = null;
    if (roomId != null) _off.remove(roomId);
    return _save();
  }
}
