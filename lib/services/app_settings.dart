import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferencias persistentes de la app.
class AppSettings extends ChangeNotifier {
  static const _kGestures = 'gestures_enabled';
  static const _kSpeed = 'playback_speed';
  static const _kKeepScreenOn = 'keep_screen_on';
  static const _kTones = 'tones_enabled';

  bool _gesturesEnabled = false;
  double _playbackSpeed = 1.0;
  bool _keepScreenOn = true;
  bool _tonesEnabled = false;

  bool get gesturesEnabled => _gesturesEnabled;
  double get playbackSpeed => _playbackSpeed;
  bool get keepScreenOn => _keepScreenOn;
  bool get tonesEnabled => _tonesEnabled;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _gesturesEnabled = prefs.getBool(_kGestures) ?? false;
    _playbackSpeed = prefs.getDouble(_kSpeed) ?? 1.0;
    _keepScreenOn = prefs.getBool(_kKeepScreenOn) ?? true;
    _tonesEnabled = prefs.getBool(_kTones) ?? false;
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

  Future<void> setKeepScreenOn(bool value) async {
    _keepScreenOn = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kKeepScreenOn, value);
  }

  Future<void> setTonesEnabled(bool value) async {
    _tonesEnabled = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kTones, value);
  }
}
