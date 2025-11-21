import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:provider/provider.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'app.dart';
import 'services/notificaciones_service.dart';

/// Handler para notificaciones en segundo plano
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
  debugPrint('📨 NOTIFICACIÓN EN SEGUNDO PLANO RECIBIDA');
  debugPrint('   Título: ${message.notification?.title}');
  debugPrint('   Mensaje: ${message.notification?.body}');
  debugPrint('   Data: ${message.data}');
  debugPrint('   Timestamp: ${DateTime.now()}');
  debugPrint('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Crear canal de notificación en Android (API 26+)
  final flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();
  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'notificaciones_channel', // Debe coincidir con el valor en AndroidManifest.xml
    'Notificaciones',
    description: 'Canal para notificaciones push de Vision Artificial',
    importance: Importance.high,
  );
  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.createNotificationChannel(channel);

  // Inicializar Firebase
  await Firebase.initializeApp();

  // Configurar handler para notificaciones en segundo plano
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  // Inicializar servicio de notificaciones
  final notificacionesService = NotificacionesService();
  await notificacionesService.initialize();

  runApp(
    MultiProvider(
      providers: [ChangeNotifierProvider.value(value: notificacionesService)],
      child: const VisionArtificialApp(),
    ),
  );
}
