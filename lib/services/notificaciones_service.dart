import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'dart:io' show Platform;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import '../config/app_constants.dart';
import 'local_storage.dart';

class NotificacionesService extends ChangeNotifier {
  static final NotificacionesService _instance =
      NotificacionesService._internal();
  factory NotificacionesService() => _instance;
  NotificacionesService._internal();

  // WebSocket
  WebSocketChannel? _channel;
  StreamSubscription? _channelSubscription;
  bool _isConnected = false;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  int _reconnectAttempts = 0;
  static const int maxReconnectAttempts = 5;
  static const Duration reconnectDelay = Duration(seconds: 3);

  // Firebase
  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  String? _fcmToken;
  LocalStorage? _localStorage;
  bool _fcmTokenRegistered =
      false; // Flag para evitar re-registros innecesarios

  // Estado
  final List<Map<String, dynamic>> _notificaciones = [];
  int _notificacionesNoLeidas = 0;
  String? _currentPerfilId;
  String? _currentToken;
  bool _isLoadingHistory = false;

  // Chat en tiempo real
  final Map<String, List<Map<String, dynamic>>> _chatMessages =
      {}; // perfilId -> [mensajes]
  final Map<String, int> _mensajesNoLeidos = {}; // perfilId -> cantidad
  String? _currentPerfilNombre;

  // Getters
  bool get isConnected => _isConnected;
  List<Map<String, dynamic>> get notificaciones =>
      List.unmodifiable(_notificaciones);
  int get notificacionesNoLeidas => _notificacionesNoLeidas;
  String? get fcmToken => _fcmToken;
  bool get isLoadingHistory => _isLoadingHistory;

  // Getters para chat
  Map<String, List<Map<String, dynamic>>> get chatMessages => _chatMessages;
  Map<String, int> get mensajesNoLeidos => _mensajesNoLeidos;
  String? get currentPerfilNombre => _currentPerfilNombre;

  /// Inicializa el servicio de notificaciones
  Future<void> initialize() async {
    // Inicializar LocalStorage
    final prefs = await SharedPreferences.getInstance();
    _localStorage = LocalStorage(prefs);

    // Cargar FCM token guardado
    final savedFcmToken = _localStorage!.getFCMToken();
    if (savedFcmToken != null) {
      _fcmToken = savedFcmToken;
      debugPrint(
        '📱 FCM Token cargado desde storage: ${_fcmToken!.substring(0, 20)}...',
      );
    }

    await _initializeLocalNotifications();
    await _initializeFirebase();
  }

  /// Inicializa notificaciones locales
  Future<void> _initializeLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      settings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );
  }

  /// Inicializa Firebase Cloud Messaging
  Future<void> _initializeFirebase() async {
    // Solicitar permisos
    NotificationSettings settings = await _firebaseMessaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    if (settings.authorizationStatus != AuthorizationStatus.authorized) {
      debugPrint('⚠️ Permisos de notificaciones no otorgados');
      return;
    }

    // Obtener token FCM
    _fcmToken = await _firebaseMessaging.getToken();
    debugPrint('📱 FCM Token obtenido: $_fcmToken');

    // Guardar FCM token en storage
    if (_fcmToken != null && _localStorage != null) {
      await _localStorage!.saveFCMToken(_fcmToken!);
      debugPrint('💾 FCM Token guardado en storage');
    }

    // Escuchar cambios de token
    _firebaseMessaging.onTokenRefresh.listen((newToken) async {
      _fcmToken = newToken;

      // Persistir nuevo token
      if (_localStorage != null) {
        await _localStorage!.saveFCMToken(newToken);
        debugPrint('💾 FCM Token actualizado en storage');
      }

      // Token cambió, permitir re-registro
      _fcmTokenRegistered = false;

      // Registrar con el backend si hay sesión activa
      if (_currentPerfilId != null && _currentToken != null && _isConnected) {
        await _registerFCMToken(newToken);
        _fcmTokenRegistered = true;
      }
    });

    // Manejar notificaciones en foreground
    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    // Manejar notificaciones cuando la app se abre desde segundo plano
    FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationOpenedApp);

    // Verificar si la app se abrió desde una notificación
    RemoteMessage? initialMessage = await _firebaseMessaging
        .getInitialMessage();
    if (initialMessage != null) {
      _handleNotificationOpenedApp(initialMessage);
    }
  }

  /// Conecta al WebSocket del servidor
  Future<void> connect(
    String perfilId,
    String authToken, {
    String? perfilNombre,
  }) async {
    _currentPerfilNombre = perfilNombre;
    if (_isConnected) {
      debugPrint('⚠️ Ya conectado al WebSocket');
      return;
    }

    _currentPerfilId = perfilId;
    _currentToken = authToken;

    try {
      // Construir URL del WebSocket desde la URL base de la API
      // Ejemplo: http://143.110.228.171:8000/api -> ws://143.110.228.171:8000/ws/notificaciones/{id}/
      final baseUrl = apiBaseUrl
          .replaceAll('http://', 'ws://')
          .replaceAll('https://', 'wss://')
          .replaceAll('/api', '');
      final wsUrl = '$baseUrl/ws/notificaciones/$perfilId/?token=$authToken';

      debugPrint('🔌 Conectando a WebSocket: $wsUrl');
      _channel = WebSocketChannel.connect(Uri.parse(wsUrl));

      _channelSubscription = _channel!.stream.listen(
        _handleWebSocketMessage,
        onError: _handleWebSocketError,
        onDone: _handleWebSocketClosed,
        cancelOnError: false,
      );

      _isConnected = true;
      _reconnectAttempts = 0;
      _startPingTimer();

      debugPrint('✅ Conectado al WebSocket de notificaciones');
      notifyListeners();

      // Registrar token FCM solo si aún no se ha registrado en esta sesión
      if (_fcmToken != null && !_fcmTokenRegistered) {
        await _registerFCMToken(_fcmToken!);
        _fcmTokenRegistered = true; // Marcar como registrado
        debugPrint('🔐 Token FCM marcado como registrado para esta sesión');
      } else if (_fcmTokenRegistered) {
        debugPrint('ℹ️ Token FCM ya registrado, omitiendo re-registro');
      }

      // Cargar historial de notificaciones desde la API REST
      await cargarHistorialNotificaciones();
    } catch (e) {
      debugPrint('❌ Error conectando al WebSocket: $e');
      _scheduleReconnect();
    }
  }

  /// Carga el historial completo de notificaciones desde la API REST
  Future<void> cargarHistorialNotificaciones() async {
    if (_isLoadingHistory || _currentPerfilId == null) return;

    try {
      _isLoadingHistory = true;
      notifyListeners();

      debugPrint('📚 Cargando historial de notificaciones desde API...');

      // Obtener notificaciones del backend (últimas 100)
      final response = await ApiService.obtenerNotificaciones(
        perfilId: _currentPerfilId!,
        limit: 100,
      );

      final notificacionesAPI = List<Map<String, dynamic>>.from(
        response['results'] ?? [],
      );

      debugPrint(
        '✅ Historial cargado: ${notificacionesAPI.length} notificaciones',
      );

      // Combinar con notificaciones existentes evitando duplicados
      final Map<int, Map<String, dynamic>> notifMap = {};

      // Agregar notificaciones existentes primero
      for (var notif in _notificaciones) {
        final id = notif['id'];
        if (id != null) {
          notifMap[id] = notif;
        }
      }

      // Agregar/actualizar con notificaciones de la API
      for (var notif in notificacionesAPI) {
        final id = notif['id'];
        if (id != null) {
          notifMap[id] = notif;
        }
      }

      // Actualizar lista ordenada por fecha (más reciente primero)
      _notificaciones.clear();
      _notificaciones.addAll(
        notifMap.values.toList()..sort((a, b) {
          final fechaA = DateTime.tryParse(a['fecha_hora'] ?? '');
          final fechaB = DateTime.tryParse(b['fecha_hora'] ?? '');
          if (fechaA == null || fechaB == null) return 0;
          return fechaB.compareTo(fechaA);
        }),
      );

      _actualizarContadorNoLeidas();
      debugPrint(
        '✅ Total notificaciones: ${_notificaciones.length}, No leídas: $_notificacionesNoLeidas',
      );
    } catch (e) {
      debugPrint('❌ Error cargando historial: $e');
    } finally {
      _isLoadingHistory = false;
      notifyListeners();
    }
  }

  /// Envía un mensaje de chat a otro perfil
  void enviarMensajeChat(
    String destinatarioId,
    String destinatarioNombre,
    String mensaje,
  ) {
    if (!_isConnected) {
      debugPrint('❌ No conectado al WebSocket');
      return;
    }

    final messageData = {
      'type': 'chat.message',
      'destinatario_id': destinatarioId,
      'destinatario_nombre': destinatarioNombre,
      'mensaje': mensaje,
    };

    _sendMessage(messageData);
    debugPrint('📤 Mensaje chat enviado a $destinatarioNombre: $mensaje');

    // Agregar mensaje propio a la lista local
    _agregarMensajeChat(destinatarioId, {
      'id': DateTime.now().millisecondsSinceEpoch,
      'remitente_id': _currentPerfilId,
      'remitente_nombre': _currentPerfilNombre ?? 'Yo',
      'destinatario_id': destinatarioId,
      'destinatario_nombre': destinatarioNombre,
      'mensaje': mensaje,
      'timestamp': DateTime.now().toIso8601String(),
      'isMe': true,
    });
  }

  /// Agrega mensaje a la lista de chat
  void _agregarMensajeChat(String perfilId, Map<String, dynamic> mensaje) {
    if (!_chatMessages.containsKey(perfilId)) {
      _chatMessages[perfilId] = [];
    }
    _chatMessages[perfilId]!.add(mensaje);
    notifyListeners();
  }

  /// Marca mensajes de un perfil como leídos
  void marcarMensajesComoLeidos(String perfilId) {
    _mensajesNoLeidos[perfilId] = 0;
    notifyListeners();
  }

  /// Obtiene mensajes de chat con un perfil específico
  List<Map<String, dynamic>> obtenerMensajesChat(String perfilId) {
    return _chatMessages[perfilId] ?? [];
  }

  /// Maneja mensajes recibidos por WebSocket
  void _handleWebSocketMessage(dynamic message) {
    try {
      debugPrint(
        '📩 Mensaje WebSocket recibido: ${message.toString().substring(0, message.toString().length > 200 ? 200 : message.toString().length)}...',
      );

      final data = json.decode(message);
      final tipo = data['type'];

      debugPrint('📨 WebSocket mensaje tipo: $tipo');

      switch (tipo) {
        case 'connection_established':
          debugPrint('✅ Conexión WebSocket establecida');
          break;

        case 'notificaciones_pendientes':
          final notificaciones = List<Map<String, dynamic>>.from(
            data['notificaciones'] ?? [],
          );
          debugPrint(
            '📊 Recibidas ${notificaciones.length} notificaciones pendientes',
          );

          // Usar Map para eliminar duplicados por ID
          final Map<int, Map<String, dynamic>> notifMap = {};
          for (var notif in notificaciones) {
            final id = notif['id'];
            if (id != null) {
              notifMap[id] = notif;
            }
          }

          _notificaciones.clear();
          _notificaciones.addAll(notifMap.values);
          _actualizarContadorNoLeidas();
          debugPrint(
            '✅ Notificaciones cargadas: ${_notificaciones.length} (sin duplicados), No leídas: $_notificacionesNoLeidas',
          );
          notifyListeners();
          break;

        case 'nueva_notificacion':
          final notificacion = Map<String, dynamic>.from(data['notificacion']);
          final notifId = notificacion['id'];

          debugPrint(
            '🔔 Nueva notificación recibida: ${notificacion['titulo']} (ID: $notifId)',
          );

          // Verificar si ya existe esta notificación
          final existeIndex = _notificaciones.indexWhere(
            (n) => n['id'] == notifId,
          );

          if (existeIndex == -1) {
            // No existe, agregarla al inicio
            _notificaciones.insert(0, notificacion);

            // Solo incrementar contador si no está leída
            if (notificacion['leida'] != true) {
              _notificacionesNoLeidas++;
            }

            _mostrarNotificacionLocal(notificacion);
            debugPrint(
              '✅ Notificación agregada (total: ${_notificaciones.length})',
            );
          } else {
            // Ya existe, actualizarla en lugar de duplicar
            _notificaciones[existeIndex] = notificacion;
            debugPrint(
              'ℹ️ Notificación ya existía, actualizada en posición $existeIndex',
            );
          }

          // Forzar actualización de UI con microtask para evitar errores de build
          Future.microtask(() => notifyListeners());
          break;

        case 'notificacion_leida':
          // SECURITY VISION: Broadcast de lectura desde otro dispositivo
          final notificacionId = data['notificacion_id'];
          final perfilNombre = data['perfil_nombre'];
          final rol = data['rol'] ?? 'desconocido';

          debugPrint(
            '📖 Notificación $notificacionId leída por $perfilNombre ($rol)',
          );

          // Actualizar TODAS las instancias con este ID
          int actualizadas = 0;
          for (var i = 0; i < _notificaciones.length; i++) {
            if (_notificaciones[i]['id'] == notificacionId) {
              _notificaciones[i]['leida'] = true;
              _notificaciones[i]['fecha_lectura'] = data['fecha_lectura'];
              actualizadas++;
            }
          }

          if (actualizadas > 0) {
            _actualizarContadorNoLeidas();
            notifyListeners();
            debugPrint('✅ $actualizadas instancia(s) actualizada(s)');
          }
          break;

        // CHAT: Mensaje de chat entrante
        case 'chat.message':
          debugPrint('💬 Mensaje de chat recibido desde WebSocket');
          final remitenteId = data['remitente_id']?.toString() ?? 'unknown';
          final remitenteNombre = data['remitente_nombre'] ?? 'Usuario';
          final mensajeTexto = data['mensaje'] ?? '';
          final timestamp =
              data['timestamp'] ?? DateTime.now().toIso8601String();

          debugPrint('   Remitente ID: $remitenteId');
          debugPrint('   Remitente Nombre: $remitenteNombre');
          debugPrint('   Mensaje: $mensajeTexto');

          final mensajeChat = {
            'id': DateTime.now().millisecondsSinceEpoch,
            'remitente_id': remitenteId,
            'remitente_nombre': remitenteNombre,
            'destinatario_id': _currentPerfilId,
            'mensaje': mensajeTexto,
            'timestamp': timestamp,
            'isMe': false,
          };

          _agregarMensajeChat(remitenteId, mensajeChat);
          debugPrint('✅ Mensaje agregado al chat de perfil $remitenteId');

          // Incrementar contador de no leídos
          _mensajesNoLeidos[remitenteId] =
              (_mensajesNoLeidos[remitenteId] ?? 0) + 1;
          debugPrint(
            '📊 Mensajes no leídos de $remitenteId: ${_mensajesNoLeidos[remitenteId]}',
          );

          // Mostrar notificación local
          _mostrarNotificacionLocal({
            'titulo': '💬 $remitenteNombre',
            'mensaje': mensajeTexto,
            'tipo': 'chat',
          });
          break;

        case 'broadcast_alerta':
          // SECURITY VISION: Alerta broadcast del jefe de seguridad
          final mensaje = data['mensaje'] ?? 'Nueva alerta del sistema';
          debugPrint('📢 Broadcast recibido: $mensaje');

          // Mostrar alerta especial
          _mostrarAlertaBroadcast(mensaje, data);
          break;

        case 'notificacion_actualizada':
          final notificacionId = data['notificacion_id'];

          // Actualizar TODAS las instancias con este ID
          int actualizadas = 0;
          for (var i = 0; i < _notificaciones.length; i++) {
            if (_notificaciones[i]['id'] == notificacionId) {
              _notificaciones[i]['leida'] = true;
              actualizadas++;
            }
          }

          if (actualizadas > 0) {
            _actualizarContadorNoLeidas();
            notifyListeners();
            debugPrint('✅ $actualizadas instancia(s) actualizada(s)');
          }
          break;

        case 'pong':
          // Respuesta al ping, conexión activa
          break;

        case 'error':
          debugPrint('❌ Error del servidor: ${data['mensaje']}');
          break;
      }
    } catch (e) {
      debugPrint('❌ Error procesando mensaje WebSocket: $e');
    }
  }

  /// Maneja errores del WebSocket
  void _handleWebSocketError(error) {
    debugPrint('❌ Error en WebSocket: $error');
    _isConnected = false;
    notifyListeners();
    _scheduleReconnect();
  }

  /// Maneja cierre del WebSocket
  void _handleWebSocketClosed() {
    debugPrint('⚠️ WebSocket cerrado');
    _isConnected = false;
    _pingTimer?.cancel();
    notifyListeners();
    _scheduleReconnect();
  }

  /// Programa reconexión automática
  void _scheduleReconnect() {
    if (_reconnectAttempts >= maxReconnectAttempts) {
      debugPrint('❌ Máximo de intentos de reconexión alcanzado');
      return;
    }

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(reconnectDelay, () {
      _reconnectAttempts++;
      debugPrint(
        '🔄 Intento de reconexión $_reconnectAttempts/$maxReconnectAttempts',
      );

      if (_currentPerfilId != null && _currentToken != null) {
        connect(_currentPerfilId!, _currentToken!);
      }
    });
  }

  /// Inicia timer de ping para mantener conexión activa
  void _startPingTimer() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      if (_isConnected && _channel != null) {
        _sendMessage({'type': 'ping'});
      }
    });
  }

  /// Envía mensaje por WebSocket
  void _sendMessage(Map<String, dynamic> message) {
    if (_isConnected && _channel != null) {
      _channel!.sink.add(json.encode(message));
    }
  }

  /// Marca una notificación como leída
  Future<void> marcarComoLeida(int notificacionId) async {
    try {
      debugPrint('📝 Marcando notificación $notificacionId como leída');

      // Actualizar TODAS las notificaciones con este ID (por si hay duplicados)
      int actualizadas = 0;
      for (var i = 0; i < _notificaciones.length; i++) {
        if (_notificaciones[i]['id'] == notificacionId &&
            !(_notificaciones[i]['leida'] ?? false)) {
          _notificaciones[i]['leida'] = true;
          actualizadas++;
        }
      }

      if (actualizadas > 0) {
        _actualizarContadorNoLeidas();
        notifyListeners(); // Actualizar UI inmediatamente
        debugPrint(
          '✅ UI actualizada - $actualizadas instancia(s) marcada(s) como leída(s)',
        );
      }

      // Enviar por WebSocket (este es el principal)
      _sendMessage({'type': 'marcar_leida', 'notificacion_id': notificacionId});

      // También actualizar por REST API (respaldo)
      try {
        await ApiService.marcarNotificacionLeida(notificacionId);
        debugPrint('✅ Notificación marcada como leída en el servidor vía REST');
      } catch (apiError) {
        debugPrint('⚠️ Error en API REST (WebSocket ya confirmó): $apiError');
        // No revertir porque WebSocket ya confirmó el cambio
      }
    } catch (e) {
      debugPrint('❌ Error crítico marcando notificación: $e');
      // Solo revertir en errores críticos (no por fallo de API REST)
    }
  }

  /// Recarga manualmente las notificaciones desde el servidor
  Future<void> recargarNotificaciones() async {
    try {
      debugPrint('🔄 Recargando notificaciones manualmente...');
      if (_currentPerfilId == null) {
        debugPrint('⚠️ No hay perfil ID para recargar notificaciones');
        return;
      }

      // Solicitar notificaciones actualizadas al servidor vía WebSocket
      _sendMessage({'type': 'obtener_notificaciones'});

      // También podríamos llamar a la API REST aquí si es necesario
      debugPrint('✅ Solicitud de recarga enviada');

      // Dar tiempo para que el servidor responda
      await Future.delayed(const Duration(milliseconds: 500));
    } catch (e) {
      debugPrint('❌ Error recargando notificaciones: $e');
    }
  }

  /// Marca todas las notificaciones como leídas
  Future<void> marcarTodasComoLeidas() async {
    try {
      _sendMessage({'type': 'marcar_todas_leidas'});
      await ApiService.marcarTodasNotificacionesLeidas();

      for (var notificacion in _notificaciones) {
        notificacion['leida'] = true;
      }
      _notificacionesNoLeidas = 0;
      notifyListeners();
    } catch (e) {
      debugPrint('❌ Error marcando todas como leídas: $e');
    }
  }

  /// Actualiza el contador de notificaciones no leídas
  void _actualizarContadorNoLeidas() {
    _notificacionesNoLeidas = _notificaciones
        .where((n) => !(n['leida'] ?? false))
        .length;
  }

  /// Registra el token FCM en el servidor
  Future<void> _registerFCMToken(String token) async {
    try {
      if (_currentPerfilId == null) {
        debugPrint('⚠️ No hay perfil ID para registrar token FCM');
        return;
      }

      debugPrint('📤 Registrando token FCM en el backend...');
      debugPrint('   - Perfil ID: $_currentPerfilId');
      debugPrint('   - Token: ${token.substring(0, 30)}...');

      final deviceInfo = await _getDeviceInfo();
      await ApiService.registrarDispositivoFCM(
        _currentPerfilId!,
        token,
        deviceInfo,
      );
      debugPrint('✅ Token FCM registrado exitosamente en el servidor');
      debugPrint('   - Dispositivo: ${deviceInfo['nombre']}');
      debugPrint('   - Plataforma: ${deviceInfo['tipo']}');
    } catch (e, stackTrace) {
      debugPrint('❌ Error registrando token FCM: $e');
      debugPrint('Stack trace: $stackTrace');
    }
  }

  /// Obtiene información del dispositivo
  Future<Map<String, dynamic>> _getDeviceInfo() async {
    final deviceInfo = DeviceInfoPlugin();

    if (Platform.isAndroid) {
      final androidInfo = await deviceInfo.androidInfo;
      return {
        'nombre': androidInfo.model,
        'tipo': 'android',
        'sistema_operativo': 'Android ${androidInfo.version.release}',
      };
    } else if (Platform.isIOS) {
      final iosInfo = await deviceInfo.iosInfo;
      return {
        'nombre': iosInfo.model,
        'tipo': 'ios',
        'sistema_operativo': 'iOS ${iosInfo.systemVersion}',
      };
    }

    return {
      'nombre': 'Desconocido',
      'tipo': 'unknown',
      'sistema_operativo': 'Unknown',
    };
  }

  /// Maneja notificaciones recibidas cuando la app está en foreground
  void _handleForegroundMessage(RemoteMessage message) {
    debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    debugPrint('📨 NOTIFICACIÓN FCM EN FOREGROUND');
    debugPrint('   Título: ${message.notification?.title}');
    debugPrint('   Mensaje: ${message.notification?.body}');
    debugPrint('   Data: ${message.data}');
    debugPrint('   From: ${message.from}');
    debugPrint('   Timestamp: ${DateTime.now()}');
    debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');

    // NO mostrar notificación local en foreground porque:
    // 1. Ya llega por WebSocket y se muestra en la lista
    // 2. Evita duplicados molestos
    // 3. El usuario ya está viendo la app
    debugPrint(
      'ℹ️ Notificación FCM recibida pero no se muestra (ya viene por WebSocket)',
    );

    // La notificación ya está en la lista gracias a WebSocket
    // Solo loguear para debugging
  }

  /// Maneja cuando se abre una notificación
  void _handleNotificationOpenedApp(RemoteMessage message) {
    debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    debugPrint('🔔 APP ABIERTA DESDE NOTIFICACIÓN');
    debugPrint('   Data: ${message.data}');
    debugPrint('   Timestamp: ${DateTime.now()}');
    debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
    // Aquí puedes navegar a una página específica según los datos
  }

  /// Muestra una notificación local
  Future<void> _mostrarNotificacionLocal(
    Map<String, dynamic> notificacion,
  ) async {
    const androidDetails = AndroidNotificationDetails(
      'notificaciones_channel',
      'Notificaciones',
      channelDescription: 'Notificaciones de Security Vision',
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _localNotifications.show(
      notificacion['id'] ?? 0,
      notificacion['titulo'] ?? 'Nueva notificación',
      notificacion['mensaje'] ?? '',
      notificationDetails,
    );
  }

  /// SECURITY VISION: Muestra alerta broadcast especial del jefe de seguridad
  Future<void> _mostrarAlertaBroadcast(
    String mensaje,
    Map<String, dynamic> data,
  ) async {
    const androidDetails = AndroidNotificationDetails(
      'broadcast_channel',
      'Alertas Broadcast',
      channelDescription: 'Alertas urgentes del jefe de seguridad',
      importance: Importance.max,
      priority: Priority.max,
      showWhen: true,
      enableVibration: true,
      playSound: true,
      styleInformation: BigTextStyleInformation(''),
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _localNotifications.show(
      999, // ID especial para broadcasts
      '🚨 ALERTA DEL JEFE DE SEGURIDAD',
      mensaje,
      notificationDetails,
    );
  }

  /// Maneja cuando se toca una notificación local
  void _onNotificationTapped(NotificationResponse response) {
    if (response.payload != null) {
      final notificacion = json.decode(response.payload!);
      debugPrint('🔔 Notificación tocada: ${notificacion['id']}');
      marcarComoLeida(notificacion['id']);
    }
  }

  /// Desconecta el WebSocket (pero mantiene credenciales para reconectar)
  void disconnect() {
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    _channelSubscription?.cancel();
    _channel?.sink.close();
    _isConnected = false;
    // NO limpiar _currentPerfilId ni _currentToken para poder reconectar
    notifyListeners();
    debugPrint('🔌 Desconectado del WebSocket (credenciales mantenidas)');
  }

  /// Limpia completamente la sesión (logout)
  void clearSession() {
    disconnect();
    _currentPerfilId = null;
    _currentToken = null;
    _fcmTokenRegistered = false; // Resetear flag para próxima sesión
    _notificaciones.clear();
    _chatMessages.clear();
    _mensajesNoLeidos.clear();
    _notificacionesNoLeidas = 0;
    notifyListeners();
    debugPrint('🧹 Sesión limpiada completamente');
  }

  /// Reconecta al WebSocket si hay sesión guardada
  /// Este método se debe llamar cuando la app vuelve a primer plano
  Future<void> reconnectIfNeeded() async {
    if (_isConnected) {
      debugPrint('✅ WebSocket ya conectado, no es necesario reconectar');
      return;
    }

    if (_currentPerfilId == null || _currentToken == null) {
      // No hay sesión guardada, intentar cargar desde storage
      if (_localStorage != null) {
        final savedToken = _localStorage!.getToken();
        final savedPerfilId = _localStorage!.getPerfilId();

        if (savedToken != null && savedPerfilId != null) {
          debugPrint('🔄 Reconectando con sesión guardada...');
          await connect(savedPerfilId.toString(), savedToken);
          return;
        }
      }

      debugPrint('⚠️ No hay sesión guardada para reconectar');
      return;
    }

    // Hay sesión activa, reconectar
    debugPrint('🔄 Reconectando WebSocket...');
    await connect(_currentPerfilId!, _currentToken!);
  }

  /// Limpia recursos
  @override
  void dispose() {
    disconnect();
    super.dispose();
  }
}
