import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

/// Настройки приложения: адрес сервера, режим streaming, id устройства.
class SettingsProvider extends ChangeNotifier {
  SettingsProvider._(this._prefs, this._baseUrl, this._streaming, this.clientId);

  final SharedPreferences _prefs;
  String _baseUrl;
  bool _streaming;

  /// Случайный id устройства — по нему сервер считает лимит запросов и статистику.
  final String clientId;

  String get baseUrl => _baseUrl;
  bool get streaming => _streaming;

  static Future<SettingsProvider> load() async {
    final prefs = await SharedPreferences.getInstance();
    var clientId = prefs.getString('clientId');
    if (clientId == null) {
      final rnd = Random.secure();
      clientId = 'android_${List.generate(8, (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
      await prefs.setString('clientId', clientId);
    }
    return SettingsProvider._(
      prefs,
      prefs.getString('baseUrl') ?? defaultBaseUrl,
      prefs.getBool('streaming') ?? true,
      clientId,
    );
  }

  Future<void> setBaseUrl(String value) async {
    var url = value.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'http://$url';
    }
    _baseUrl = url;
    await _prefs.setString('baseUrl', url);
    notifyListeners();
  }

  Future<void> setStreaming(bool value) async {
    _streaming = value;
    await _prefs.setBool('streaming', value);
    notifyListeners();
  }
}
