import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens/dashboard_page.dart';
import 'screens/notifications_page.dart';
import 'screens/profile_page.dart';
import 'screens/scan_qr_screen.dart';
import 'screens/login_screen.dart';
import 'screens/chat_page.dart';
import 'services/auth_service.dart';
import 'services/api_client.dart';
import 'services/api_service.dart';
import 'services/local_storage.dart';
import 'config/app_constants.dart';

class VisionArtificialApp extends StatefulWidget {
  const VisionArtificialApp({super.key});

  @override
  State<VisionArtificialApp> createState() => _VisionArtificialAppState();
}

class _VisionArtificialAppState extends State<VisionArtificialApp> {
  AuthService? _authService;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    final prefs = await SharedPreferences.getInstance();
    _authService = AuthService(
      apiClient: ApiClient(baseUrl: apiBaseUrl),
      localStorage: LocalStorage(prefs),
    );

    await _authService!.initialize();

    // Si la sesión fue restaurada automáticamente, configurar ApiService
    if (_authService!.isAuthenticated && _authService!.token != null) {
      if (kDebugMode) {
        print('[App] 🔄 Sesión restaurada, configurando ApiService...');
      }
      ApiService.setToken(_authService!.token!);
    }

    setState(() {
      if (kDebugMode) {
        print(
          '[App] Determinando pantalla inicial: isAuthenticated=${_authService!.isAuthenticated}, perfil=${_authService!.perfil}',
        );
      }
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return MaterialApp(
        home: Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }

    // Determinar pantalla inicial según el estado de autenticación
    Widget homeScreen;
    if (_authService!.isAuthenticated) {
      homeScreen = DashboardPage(authService: _authService!);
    } else if (_authService!.perfil != null) {
      homeScreen = LoginScreen(authService: _authService!);
    } else {
      homeScreen = const ScanQrScreen();
    }

    return MaterialApp(
      title: 'Vision Artificial',
      theme: ThemeData(primarySwatch: Colors.indigo, useMaterial3: true),
      darkTheme: ThemeData.dark(useMaterial3: true),
      home: homeScreen,
      onGenerateRoute: (settings) {
        // Pasar authService a las rutas que lo necesitan
        switch (settings.name) {
          case '/scan':
            return MaterialPageRoute(builder: (_) => const ScanQrScreen());
          case '/login':
            return MaterialPageRoute(
              builder: (_) => LoginScreen(authService: _authService!),
            );
          case '/dashboard':
            return MaterialPageRoute(
              builder: (_) => DashboardPage(authService: _authService!),
            );
          case '/notifications':
            return MaterialPageRoute(builder: (_) => const NotificationsPage());
          case '/profile':
            return MaterialPageRoute(builder: (_) => const ProfilePage());
          case '/chat':
            return MaterialPageRoute(builder: (_) => const ChatPage());
          default:
            return MaterialPageRoute(builder: (_) => const ScanQrScreen());
        }
      },
    );
  }
}
