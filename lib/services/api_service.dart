import 'api_client.dart';
import '../config/app_constants.dart';

class ApiService {
  static final ApiClient _client = ApiClient(baseUrl: apiBaseUrl);

  /// Configura el token de autenticación
  static void setToken(String token) {
    _client.setToken(token);
  }

  /// Limpia el token de autenticación
  static void clearToken() {
    _client.clearToken();
  }

  // ==================== NOTIFICACIONES ====================

  /// Obtiene las notificaciones del perfil
  static Future<Map<String, dynamic>> obtenerNotificaciones({
    String? perfilId,
    int? limit,
    String? prioridad,
    String? tipo,
    bool? leida,
  }) async {
    final queryParams = <String, dynamic>{};
    if (perfilId != null) queryParams['perfil_id'] = perfilId;
    if (limit != null) queryParams['limit'] = limit;
    if (prioridad != null) queryParams['prioridad'] = prioridad;
    if (tipo != null) queryParams['tipo'] = tipo;
    if (leida != null) queryParams['leida'] = leida;

    final response = await _client.get(
      '/notificaciones/',
      queryParameters: queryParams,
    );

    if (response.statusCode == 200) {
      // Backend retorna {count: X, results: [...]}
      if (response.data is Map<String, dynamic>) {
        return response.data as Map<String, dynamic>;
      }
      // Fallback por si retorna lista directamente
      return {
        'count': (response.data as List).length,
        'results': response.data as List,
      };
    }
    throw Exception('Error obteniendo notificaciones');
  }

  /// Obtiene notificaciones no leídas
  static Future<List<Map<String, dynamic>>>
  obtenerNotificacionesNoLeidas() async {
    final response = await _client.get('/notificaciones/no_leidas/');

    if (response.statusCode == 200) {
      return List<Map<String, dynamic>>.from(response.data ?? []);
    }
    throw Exception('Error obteniendo notificaciones no leídas');
  }

  /// Marca una notificación como leída
  static Future<void> marcarNotificacionLeida(int notificacionId) async {
    final response = await _client.post(
      '/notificaciones/$notificacionId/marcar_leida/',
    );

    if (response.statusCode != 200) {
      throw Exception('Error marcando notificación como leída');
    }
  }

  /// Marca todas las notificaciones como leídas
  static Future<void> marcarTodasNotificacionesLeidas() async {
    final response = await _client.post('/notificaciones/marcar_todas_leidas/');

    if (response.statusCode != 200) {
      throw Exception('Error marcando todas como leídas');
    }
  }

  // ==================== DISPOSITIVOS FCM ====================

  /// Registra un dispositivo FCM
  static Future<void> registrarDispositivoFCM(
    String perfilId,
    String token,
    Map<String, dynamic> deviceInfo,
  ) async {
    final response = await _client.post(
      '/dispositivos-fcm/',
      data: {
        'perfil': perfilId,
        'token_fcm': token,
        'dispositivo_id': deviceInfo['nombre'],
        'plataforma': deviceInfo['tipo'],
      },
    );

    if (response.statusCode != 201 && response.statusCode != 200) {
      throw Exception('Error registrando dispositivo FCM');
    }
  }

  /// Desactiva un dispositivo FCM
  static Future<void> desactivarDispositivoFCM(String token) async {
    final response = await _client.post(
      '/dispositivos-fcm/desactivar/',
      data: {'token': token},
    );

    if (response.statusCode != 200) {
      throw Exception('Error desactivando dispositivo FCM');
    }
  }

  /// Obtiene los dispositivos FCM del perfil
  static Future<List<Map<String, dynamic>>> obtenerDispositivosFCM() async {
    final response = await _client.get('/dispositivos-fcm/');

    if (response.statusCode == 200) {
      return List<Map<String, dynamic>>.from(response.data ?? []);
    }
    throw Exception('Error obteniendo dispositivos FCM');
  }

  // ==================== PERFILES ====================

  /// Obtiene todos los perfiles disponibles para chat
  static Future<List<Map<String, dynamic>>> obtenerPerfiles() async {
    final response = await _client.get('/perfiles/');

    if (response.statusCode == 200) {
      return List<Map<String, dynamic>>.from(response.data ?? []);
    }
    throw Exception('Error obteniendo perfiles');
  }
}
