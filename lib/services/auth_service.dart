import 'package:flutter/foundation.dart';
import 'dart:io' show Platform;
import 'package:device_info_plus/device_info_plus.dart';
import '../models/profile_model.dart';
import 'api_client.dart';
import 'local_storage.dart';

class AuthService extends ChangeNotifier {
  final ApiClient _apiClient;
  final LocalStorage _localStorage;

  ProfileModel? _perfil;
  bool _isAuthenticated = false;
  bool _isLoading = false;
  String? _token;

  ProfileModel? get perfil => _perfil;
  bool get isAuthenticated => _isAuthenticated;
  bool get isLoading => _isLoading;
  String? get token => _token;

  AuthService({
    required ApiClient apiClient,
    required LocalStorage localStorage,
  }) : _apiClient = apiClient,
       _localStorage = localStorage;

  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();

    if (kDebugMode) {
      print('[AuthService] 🚀 Iniciando initialize...');
    }

    // Primero cargar datos guardados
    final savedToken = _localStorage.getToken();
    final savedPerfilId = _localStorage.getPerfilId();

    if (kDebugMode) {
      print('[AuthService] 💾 Datos guardados:');
      print(
        '  - Token: ${savedToken != null ? savedToken.substring(0, 20) + "..." : "NULL"}',
      );
      print('  - Perfil ID: $savedPerfilId');
    }

    // Verificar si el dispositivo está vinculado
    final dispositivoId = await _getDeviceId();
    final isVinculado = await verificarDispositivo(dispositivoId);

    if (kDebugMode) {
      print('[AuthService] 📱 Dispositivo vinculado: $isVinculado');
      print('[AuthService] 👤 Perfil después de verificar: $_perfil');
    }

    if (isVinculado && _perfil != null) {
      // El dispositivo está vinculado
      if (savedToken != null) {
        // Hay token guardado, restaurar sesión automáticamente
        _token = savedToken;
        _apiClient.setToken(savedToken);
        _isAuthenticated = true;

        if (kDebugMode) {
          print(
            '[AuthService] ✅ Sesión restaurada automáticamente con token guardado',
          );
          print('[AuthService] 🔑 Token: ${savedToken.substring(0, 20)}...');
        }
      } else {
        // Dispositivo vinculado pero no hay sesión activa
        _isAuthenticated = false;
        if (kDebugMode) {
          print('[AuthService] ⏳ Dispositivo vinculado, esperando login');
        }
      }
    } else {
      // Si no está vinculado, verificarDispositivo ya limpió los datos
      _isAuthenticated = false;
      if (kDebugMode) {
        print('[AuthService] ❌ Dispositivo no vinculado');
      }
    }

    _isLoading = false;
    if (kDebugMode) {
      print('[AuthService] ✅ Initialize completado:');
      print('  - isAuthenticated: $_isAuthenticated');
      print('  - perfil: ${_perfil?.nombre ?? "NULL"}');
      print('  - token: ${_token != null ? "presente" : "ausente"}');
    }
    notifyListeners();
  }

  Future<String> _getDeviceId() async {
    // Importar el servicio de device_id
    final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
    if (Platform.isAndroid) {
      final androidInfo = await deviceInfo.androidInfo;
      return androidInfo.id;
    } else if (Platform.isIOS) {
      final iosInfo = await deviceInfo.iosInfo;
      return iosInfo.identifierForVendor ?? 'unknown';
    }
    return 'unknown';
  }

  Future<bool> verificarDispositivo(String dispositivoId) async {
    try {
      final response = await _apiClient.post(
        '/verificar_dispositivo/',
        data: {'dispositivo_id': dispositivoId},
        auth: false,
      );
      final data = response.data as Map<String, dynamic>;
      final vinculado = data['vinculado'] as bool;

      if (vinculado && data.containsKey('perfil')) {
        // Guardar el perfil vinculado
        final perfilData = data['perfil'] as Map<String, dynamic>;
        _perfil = ProfileModel.fromJson(perfilData);
        await _localStorage.savePerfilId(_perfil!.id);
        return true;
      } else {
        // Si no está vinculado, limpiar cualquier dato residual en SharedPreferences
        if (kDebugMode) {
          print(
            '[AuthService] Dispositivo no vinculado, limpiando datos locales...',
          );
        }
        await _localStorage.deleteToken();
        await _localStorage.deletePerfilId();
        _perfil = null;
        _token = null;
        _isAuthenticated = false;
        return false;
      }
    } catch (e) {
      if (kDebugMode) {
        print('[AuthService] Error verificando dispositivo: $e');
      }
      // En caso de error, también limpiar datos locales
      await _localStorage.deleteToken();
      await _localStorage.deletePerfilId();
      _perfil = null;
      _token = null;
      _isAuthenticated = false;
      return false;
    }
  }

  Future<void> vincularPerfil(String token, String dispositivoId) async {
    _isLoading = true;
    notifyListeners();
    try {
      if (kDebugMode) {
        print(
          '[AuthService] Enviando vinculación: token=$token, dispositivoId=$dispositivoId',
        );
      }
      final response = await _apiClient.post(
        '/vincular_perfil/',
        data: {'token': token, 'dispositivo_id': dispositivoId},
        auth: false,
      );
      if (kDebugMode) {
        print('[AuthService] Respuesta backend: ${response.data}');
      }
      final data = response.data as Map<String, dynamic>;
      final perfilData = data['perfil'] as Map<String, dynamic>;
      _perfil = ProfileModel.fromJson(perfilData);
      if (_perfil != null) {
        await _localStorage.savePerfilId(_perfil!.id);
      }
      // No guardar el token ni marcar como autenticado aquí
    } catch (e, st) {
      if (kDebugMode) {
        print('[AuthService] Error en vinculación: $e');
      }
      if (kDebugMode) {
        print('[AuthService] Stacktrace: $st');
      }
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loginPerfil(int perfilId, String password) async {
    _isLoading = true;
    notifyListeners();
    try {
      if (kDebugMode) {
        print('[AuthService] 🔐 Intentando login para perfil $perfilId');
      }

      final response = await _apiClient.patch(
        '/perfiles/$perfilId/iniciar_sesion/',
        data: {'contraseña': password},
        auth: false,
      );
      final data = response.data as Map<String, dynamic>;
      _token = data['token'] as String?;

      if (kDebugMode) {
        print('[AuthService] 📥 Respuesta del servidor:');
        print(
          '  - Token recibido: ${_token != null ? _token!.substring(0, 20) + "..." : "NULL"}',
        );
        print('  - Perfil en respuesta: ${data.containsKey('perfil')}');
      }

      if (data.containsKey('perfil') && data['perfil'] != null) {
        final perfilData = data['perfil'] as Map<String, dynamic>;
        _perfil = ProfileModel.fromJson(perfilData);
        if (_perfil != null) {
          await _localStorage.savePerfilId(_perfil!.id);
          if (kDebugMode) {
            print('[AuthService] 💾 Perfil ID guardado: ${_perfil!.id}');
          }
        }
      }

      if (_token != null) {
        final saved = await _localStorage.saveToken(_token!);
        _apiClient.setToken(_token!);
        _isAuthenticated = true;

        if (kDebugMode) {
          print('[AuthService] ✅ Login exitoso - Token guardado: $saved');
          print(
            '[AuthService] 🔑 Token guardado: ${_token!.substring(0, 20)}...',
          );

          // Verificar inmediatamente que se guardó
          final verificacion = _localStorage.getToken();
          print(
            '[AuthService] 🔍 Verificación inmediata: ${verificacion != null ? "Token encontrado" : "Token NO encontrado"}',
          );
          if (verificacion != null) {
            print(
              '[AuthService] ✅ Token verificado: ${verificacion.substring(0, 20)}...',
            );
          }
        }
      } else {
        _isAuthenticated = false;
        if (kDebugMode) {
          print('[AuthService] ❌ Login falló - No se recibió token');
        }
      }
    } catch (e, st) {
      if (kDebugMode) {
        print('[AuthService] ❌ Error en loginPerfil: $e');
        print('[AuthService] Stacktrace: $st');
      }
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadPerfil(int perfilId) async {
    try {
      // Verificar que el token existe antes de usarlo
      if (_token == null) {
        throw Exception('Token de sesión no disponible');
      }

      // Usar el endpoint mi_perfil que acepta el token de sesión
      final response = await _apiClient.patch(
        '/perfiles/mi_perfil/',
        data: {'token': _token},
        auth: false,
      );
      final data = response.data as Map<String, dynamic>;
      _perfil = ProfileModel.fromJson(data);
      _isAuthenticated = true;
      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> logout({bool desvincular = false}) async {
    try {
      // Si se quiere desvincular, llamar al endpoint
      if (desvincular) {
        final dispositivoId = await _getDeviceId();
        await _apiClient.post(
          '/desvincular_perfil/',
          data: {'dispositivo_id': dispositivoId},
          auth: false,
        );

        // Solo al desvincular eliminamos TODO (incluyendo FCM token)
        await _localStorage.deleteToken();
        await _localStorage.deletePerfilId();
        await _localStorage.deleteFCMToken();
        _perfil = null;
        _token = null;
        _isAuthenticated = false;
        _apiClient.clearToken();

        if (kDebugMode) {
          print('[AuthService] Dispositivo desvinculado completamente');
        }
      } else {
        // Solo cerrar sesión: eliminar token pero mantener perfil y FCM token
        await _localStorage.deleteToken();
        _token = null;
        _isAuthenticated = false;
        _apiClient.clearToken();
        // NO eliminamos _perfil, perfilId ni FCM token
        // Para que al reabrir la app vaya directo a login
        // y mantenga notificaciones push activas

        if (kDebugMode) {
          print(
            '[AuthService] Sesión cerrada (dispositivo sigue vinculado, push activo)',
          );
        }
      }

      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        print('[AuthService] Error en logout: $e');
      }

      // Limpiar localmente según el tipo de logout
      if (desvincular) {
        await _localStorage.deleteToken();
        await _localStorage.deletePerfilId();
        await _localStorage.deleteFCMToken();
        _perfil = null;
      } else {
        await _localStorage.deleteToken();
      }

      _token = null;
      _isAuthenticated = false;
      _apiClient.clearToken();
      notifyListeners();
    }
  }
}
