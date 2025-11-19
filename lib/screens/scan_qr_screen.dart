import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../services/auth_service.dart';
import '../services/api_client.dart';
import '../services/local_storage.dart';
import '../config/app_constants.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'login_page.dart';
import '../services/device_id_service.dart';

class ScanQrScreen extends StatefulWidget {
  const ScanQrScreen({super.key});

  @override
  State<ScanQrScreen> createState() => _ScanQrScreenState();
}

class _ScanQrScreenState extends State<ScanQrScreen> {
  bool _scanning = false;
  String? _error;

  void _onDetect(BarcodeCapture capture) async {
    if (_scanning) return;
    setState(() => _scanning = true);
    final barcode = capture.barcodes.first;
    final token = barcode.rawValue;
    if (token == null || token.isEmpty) {
      setState(() {
        _error = 'QR inválido.';
        _scanning = false;
      });
      return;
    }
    try {
      final dispositivoId = await getDeviceId();
      final authService = AuthService(
        apiClient: ApiClient(baseUrl: apiBaseUrl),
        localStorage: LocalStorage(await SharedPreferences.getInstance()),
      );
      await authService.vincularPerfil(token, dispositivoId);
      if (authService.perfil == null) throw Exception('Vinculación fallida');
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (loginContext) => LoginPage(
            perfil: authService.perfil!,
            onLogin: (password) async {
              try {
                await authService.loginPerfil(authService.perfil!.id, password);
                if (authService.isAuthenticated) {
                  // ignore: use_build_context_synchronously
                  Navigator.pushReplacementNamed(loginContext, '/dashboard');
                }
              } catch (e) {
                // Error manejado en LoginPage
                rethrow;
              }
            },
          ),
        ),
      );
    } catch (e) {
      String errorMsg = e.toString();
      if (errorMsg.contains('Token inválido') ||
          errorMsg.contains('ya usado')) {
        setState(() {
          _error =
              'El QR es inválido o ya fue usado. Solicita uno nuevo al administrador.';
          _scanning = false;
        });
      } else {
        setState(() {
          _error = 'Error al vincular: $errorMsg';
          _scanning = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF4F46E5),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.qr_code_scanner, size: 80, color: Colors.white),
                const SizedBox(height: 24),
                const Text(
                  'Escanea el QR para vincular tu perfil',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Acerca el código QR proporcionado por el administrador para registrar tu perfil en este dispositivo.',
                  style: TextStyle(color: Colors.white70, fontSize: 16),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 40),
                SizedBox(
                  height: 250,
                  width: 250,
                  child: MobileScanner(onDetect: _onDetect),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
