import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferensi aplikasi yang disimpan lokal di perangkat.
class AppPreferences extends ChangeNotifier {
  AppPreferences._();
  static final instance = AppPreferences._();

  static const _kReduceMotion = 'pref_reduce_motion';
  static const _kCompactFeed = 'pref_compact_feed';
  static const _kNotifications = 'pref_notifications';

  SharedPreferences? _prefs;
  bool reduceMotion = false;
  bool compactFeed = false;
  bool notificationsEnabled = true;

  Future<void> load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (_) {
      _prefs = null;
    }
    reduceMotion = _prefs?.getBool(_kReduceMotion) ?? false;
    compactFeed = _prefs?.getBool(_kCompactFeed) ?? false;
    notificationsEnabled = _prefs?.getBool(_kNotifications) ?? true;
    notifyListeners();
  }

  Future<void> setReduceMotion(bool value) async {
    if (reduceMotion == value) return;
    reduceMotion = value;
    notifyListeners();
    await _prefs?.setBool(_kReduceMotion, value);
  }

  Future<void> setCompactFeed(bool value) async {
    if (compactFeed == value) return;
    compactFeed = value;
    notifyListeners();
    await _prefs?.setBool(_kCompactFeed, value);
  }

  Future<void> setNotificationsEnabled(bool value) async {
    if (notificationsEnabled == value) return;
    notificationsEnabled = value;
    notifyListeners();
    await _prefs?.setBool(_kNotifications, value);
  }
}
