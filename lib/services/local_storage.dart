import 'package:shared_preferences/shared_preferences.dart';

class LocalStorage {
  static const String _tokenKey = 'perfil_token';
  static const String _perfilIdKey = 'perfil_id';
  static const String _fcmTokenKey = 'fcm_token';

  final SharedPreferences _prefs;

  LocalStorage(this._prefs);

  String? getToken() {
    return _prefs.getString(_tokenKey);
  }

  Future<bool> saveToken(String token) async {
    return await _prefs.setString(_tokenKey, token);
  }

  Future<bool> deleteToken() async {
    return await _prefs.remove(_tokenKey);
  }

  int? getPerfilId() {
    return _prefs.getInt(_perfilIdKey);
  }

  Future<bool> savePerfilId(int perfilId) async {
    return await _prefs.setInt(_perfilIdKey, perfilId);
  }

  Future<bool> deletePerfilId() async {
    return await _prefs.remove(_perfilIdKey);
  }

  // FCM Token
  String? getFCMToken() {
    return _prefs.getString(_fcmTokenKey);
  }

  Future<bool> saveFCMToken(String fcmToken) async {
    return await _prefs.setString(_fcmTokenKey, fcmToken);
  }

  Future<bool> deleteFCMToken() async {
    return await _prefs.remove(_fcmTokenKey);
  }

  Future<void> clear() async {
    await _prefs.clear();
  }
}
