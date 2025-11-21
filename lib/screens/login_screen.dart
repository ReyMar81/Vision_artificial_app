import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../services/notificaciones_service.dart';
import '../services/api_service.dart';

class LoginScreen extends StatefulWidget {
  final AuthService authService;

  const LoginScreen({super.key, required this.authService});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _passwordController = TextEditingController();
  bool _isAuthenticating = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    // Verificar que hay un perfil vinculado
    if (widget.authService.perfil == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.pushReplacementNamed(context, '/scan');
        }
      });
    }
  }

  Future<void> _handleLogin() async {
    if (widget.authService.perfil == null) {
      setState(() {
        _errorMessage = 'Error: No hay perfil vinculado a este dispositivo.';
      });
      return;
    }

    setState(() {
      _isAuthenticating = true;
      _errorMessage = null;
    });

    try {
      await widget.authService.loginPerfil(
        widget.authService.perfil!.id,
        _passwordController.text,
      );

      if (widget.authService.isAuthenticated && mounted) {
        // Configurar API service con el token
        ApiService.setToken(widget.authService.token!);

        // Conectar al servicio de notificaciones
        final notificacionesService = context.read<NotificacionesService>();
        await notificacionesService.connect(
          widget.authService.perfil!.id.toString(),
          widget.authService.token!,
          perfilNombre: widget.authService.perfil!.nombre,
        );

        debugPrint('✅ Conectado al servicio de notificaciones');

        Navigator.pushReplacementNamed(context, '/dashboard');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Contraseña incorrecta. Intenta nuevamente.';
          _isAuthenticating = false;
        });
      }
    }
  }

  Future<void> _handleDesvincular() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Desvincular dispositivo'),
        content: const Text(
          '¿Estás seguro de que deseas desvincular este dispositivo?\n\n'
          'Deberás escanear un nuevo código QR para volver a usar la app.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Desvincular'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      // Desconectar servicio de notificaciones
      final notificacionesService = context.read<NotificacionesService>();
      notificacionesService.disconnect();
      ApiService.clearToken();

      await widget.authService.logout(desvincular: true);
      if (mounted) {
        Navigator.pushReplacementNamed(context, '/scan');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final perfil = widget.authService.perfil;

    if (perfil == null) {
      // No hay perfil vinculado, redirigir al scan
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Navigator.pushReplacementNamed(context, '/scan');
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: const Color(0xFF6366F1),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Avatar
                CircleAvatar(
                  radius: 64,
                  backgroundColor: Colors.white,
                  child: Text(
                    _getInitials(perfil.nombre, perfil.apellido),
                    style: const TextStyle(
                      fontSize: 48,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF6366F1),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Nombre del usuario
                Text(
                  '${perfil.nombre} ${perfil.apellido}',
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'CI: ${perfil.ci}',
                  style: const TextStyle(fontSize: 18, color: Colors.white70),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    // ignore: deprecated_member_use
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.phone_android, color: Colors.white, size: 16),
                      SizedBox(width: 8),
                      Text(
                        'Dispositivo vinculado',
                        style: TextStyle(color: Colors.white, fontSize: 14),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 40),

                // Campo de contraseña
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        // ignore: deprecated_member_use
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: TextField(
                    controller: _passwordController,
                    obscureText: true,
                    enabled: !_isAuthenticating,
                    decoration: InputDecoration(
                      hintText: 'Contraseña',
                      prefixIcon: const Icon(
                        Icons.lock,
                        color: Color(0xFF6366F1),
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.all(20),
                    ),
                    style: const TextStyle(fontSize: 18, color: Colors.black),
                    onSubmitted: (_) => _handleLogin(),
                  ),
                ),

                if (_errorMessage != null && _errorMessage!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.shade100,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: Colors.red),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(color: Colors.red),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                const SizedBox(height: 24),

                // Botón de login
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isAuthenticating ? null : _handleLogin,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF6366F1),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 4,
                    ),
                    child: _isAuthenticating
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text(
                            'Iniciar sesión',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 32),
                const Divider(color: Colors.white30),
                const SizedBox(height: 16),

                // Botón para desvincular
                TextButton.icon(
                  onPressed: _isAuthenticating ? null : _handleDesvincular,
                  icon: const Icon(Icons.link_off, color: Colors.white70),
                  label: const Text(
                    'Desvincular este dispositivo',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _getInitials(String nombre, String apellido) {
    String n = nombre.isNotEmpty ? nombre.trim().split(' ')[0] : '';
    String a = apellido.isNotEmpty ? apellido.trim().split(' ')[0] : '';
    return (n.isNotEmpty ? n[0] : '') + (a.isNotEmpty ? a[0] : '');
  }

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }
}
