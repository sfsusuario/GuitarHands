import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferencias persistentes de la app.
class AppSettings extends ChangeNotifier {
  static const _kGestures = 'gestures_enabled';
  static const _kSpeed = 'playback_speed';

  bool _gesturesEnabled = false;
  double _playbackSpeed = 1.0;

  bool get gesturesEnabled => _gesturesEnabled;
  double get playbackSpeed => _playbackSpeed;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _gesturesEnabled = prefs.getBool(_kGestures) ?? false;
    _playbackSpeed = prefs.getDouble(_kSpeed) ?? 1.0;
    notifyListeners();
  }

  Future<void> setGesturesEnabled(bool value) async {
    _gesturesEnabled = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kGestures, value);
  }

  Future<void> setPlaybackSpeed(double value) async {
    _playbackSpeed = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kSpeed, value);
  }
}
