import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../services/notificaciones_service.dart';
import '../services/api_service.dart';
import 'notifications_page.dart';
import 'chat_page.dart';

class DashboardPage extends StatefulWidget {
  final AuthService authService;

  const DashboardPage({super.key, required this.authService});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  List<Map<String, dynamic>> _perfilesDisponibles = [];
  bool _loadingPerfiles = false;

  @override
  void initState() {
    super.initState();
    // Agregar observer para detectar cuando la app vuelve a primer plano
    WidgetsBinding.instance.addObserver(this);

    // Asegurar que el token esté configurado antes de cargar datos
    _inicializarDashboard();
  }

  Future<void> _inicializarDashboard() async {
    debugPrint('🚀 Inicializando Dashboard...');

    // 1. Asegurar que ApiService tiene el token
    if (widget.authService.isAuthenticated &&
        widget.authService.token != null) {
      ApiService.setToken(widget.authService.token!);
      debugPrint(
        '✅ Token configurado en ApiService: ${widget.authService.token!.substring(0, 20)}...',
      );
    } else {
      debugPrint('⚠️ No hay token disponible para ApiService');
    }

    // 2. Conectar WebSocket si no está conectado (sesión restaurada)
    await _inicializarConexionNotificaciones();

    // 3. Cargar perfiles para el chat
    await _cargarPerfiles();

    debugPrint('✅ Dashboard inicializado');
  }

  Future<void> _inicializarConexionNotificaciones() async {
    if (!widget.authService.isAuthenticated ||
        widget.authService.token == null) {
      debugPrint('⚠️ No hay sesión autenticada para conectar WebSocket');
      return;
    }

    try {
      final notificacionesService = context.read<NotificacionesService>();

      if (!notificacionesService.isConnected) {
        debugPrint('🔄 Dashboard: Conectando WebSocket (sesión restaurada)...');
        await notificacionesService.connect(
          widget.authService.perfil!.id.toString(),
          widget.authService.token!,
          perfilNombre: widget.authService.perfil!.nombre,
        );
        debugPrint('✅ WebSocket conectado desde Dashboard');
      } else {
        debugPrint('✅ WebSocket ya está conectado');
      }
    } catch (e) {
      debugPrint('❌ Error conectando WebSocket desde Dashboard: $e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    debugPrint('📱 App lifecycle cambió a: $state');

    // Cuando la app vuelve a primer plano, reconectar WebSocket si es necesario
    if (state == AppLifecycleState.resumed) {
      debugPrint('🔄 App volvió a primer plano, verificando conexión...');
      _reconectarSiEsNecesario();
      // También recargar perfiles si la lista está vacía
      if (_perfilesDisponibles.isEmpty && !_loadingPerfiles) {
        debugPrint('🔄 Recargando perfiles...');
        _cargarPerfiles();
      }
    }
  }

  Future<void> _reconectarSiEsNecesario() async {
    try {
      final notificacionesService = context.read<NotificacionesService>();
      await notificacionesService.reconnectIfNeeded();
    } catch (e) {
      debugPrint('❌ Error reconectando: $e');
    }
  }

  Future<void> _cargarPerfiles() async {
    if (_loadingPerfiles) return;

    setState(() => _loadingPerfiles = true);

    try {
      debugPrint('📋 Cargando lista de perfiles para chat...');
      final perfiles = await ApiService.obtenerPerfiles();

      // Filtrar el perfil actual
      final perfilActualId = widget.authService.perfil?.id;
      final perfilesFiltrados = perfiles
          .where((p) => p['id'] != perfilActualId)
          .toList();

      debugPrint(
        '✅ Perfiles cargados: ${perfilesFiltrados.length} disponibles',
      );

      if (mounted) {
        setState(() {
          _perfilesDisponibles = perfilesFiltrados;
          _loadingPerfiles = false;
        });
      }
    } catch (e, stackTrace) {
      debugPrint('❌ Error cargando perfiles: $e');
      debugPrint('Stack trace: $stackTrace');
      if (mounted) {
        setState(() => _loadingPerfiles = false);
      }
    }
  }

  Future<void> _handleLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cerrar sesión'),
        content: const Text(
          '¿Qué deseas hacer?\n\n'
          '• Cerrar sesión: Solo cierra tu sesión actual (el dispositivo sigue vinculado)\n'
          '• Desvincular: Elimina la vinculación del dispositivo (necesitarás un nuevo QR)',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Solo cerrar sesión'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Desvincular'),
          ),
        ],
      ),
    );

    if (confirm != false) {
      // Limpiar completamente la sesión de notificaciones
      final notificacionesService = context.read<NotificacionesService>();
      notificacionesService.clearSession();

      if (confirm == null) {
        // Desvincular
        await widget.authService.logout(desvincular: true);
        if (mounted) {
          Navigator.pushNamedAndRemoveUntil(context, '/scan', (route) => false);
        }
      } else {
        // Solo cerrar sesión
        await widget.authService.logout(desvincular: false);
        if (mounted) {
          Navigator.pushNamedAndRemoveUntil(
            context,
            '/login',
            (route) => false,
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final perfil = widget.authService.perfil;
    final screens = [
      _buildHomeScreen(perfil),
      _buildNotificationsScreen(),
      _buildChatScreen(),
      _buildProfileScreen(perfil),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Vision Artificial'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _handleLogout,
            tooltip: 'Cerrar sesión',
          ),
        ],
      ),
      body: screens[_selectedIndex],
      bottomNavigationBar: Consumer<NotificacionesService>(
        builder: (context, notificacionesService, child) {
          final cantidadNoLeidas = notificacionesService.notificacionesNoLeidas;

          return NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (index) {
              setState(() => _selectedIndex = index);
            },
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: 'Inicio',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: cantidadNoLeidas > 0,
                  label: Text('$cantidadNoLeidas'),
                  child: const Icon(Icons.notifications_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: cantidadNoLeidas > 0,
                  label: Text('$cantidadNoLeidas'),
                  child: const Icon(Icons.notifications),
                ),
                label: 'Notificaciones',
              ),
              const NavigationDestination(
                icon: Icon(Icons.chat_outlined),
                selectedIcon: Icon(Icons.chat),
                label: 'Chat',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Perfil',
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHomeScreen(perfil) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 32,
                    child: Text(
                      perfil != null &&
                              perfil.nombre.isNotEmpty &&
                              perfil.apellido.isNotEmpty
                          ? '${perfil.nombre[0]}${perfil.apellido[0]}'
                          : 'U',
                      style: const TextStyle(fontSize: 24),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          perfil != null
                              ? '${perfil.nombre} ${perfil.apellido}'
                              : 'Usuario',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          perfil != null ? 'CI: ${perfil.ci}' : '',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('Resumen', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildStatCard(
                  context,
                  'Cámaras Activas',
                  '5',
                  Icons.videocam,
                  Colors.blue,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildStatCard(
                  context,
                  'Alertas Hoy',
                  '3',
                  Icons.warning,
                  Colors.orange,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildStatCard(
                  context,
                  'Reportes',
                  '12',
                  Icons.description,
                  Colors.green,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildStatCard(
                  context,
                  'Tiempo Activo',
                  '8h',
                  Icons.access_time,
                  Colors.purple,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            'Acciones Rápidas',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          _buildQuickAction(
            context,
            'Crear Reporte',
            Icons.add_circle_outline,
            () {},
          ),
          _buildQuickAction(
            context,
            'Ver Cámaras',
            Icons.videocam_outlined,
            () {},
          ),
          _buildQuickAction(context, 'Historial', Icons.history, () {}),
        ],
      ),
    );
  }

  Widget _buildStatCard(
    BuildContext context,
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Icon(icon, size: 32, color: color),
            const SizedBox(height: 8),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              title,
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickAction(
    BuildContext context,
    String title,
    IconData icon,
    VoidCallback onTap,
  ) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: onTap,
      ),
    );
  }

  Widget _buildNotificationsScreen() {
    // Usar la pantalla de notificaciones real con datos del servicio
    return const NotificationsPage();
  }

  Widget _buildChatScreen() {
    return Consumer<NotificacionesService>(
      builder: (context, service, child) {
        // Mostrar indicador de carga
        if (_loadingPerfiles) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Cargando perfiles...'),
              ],
            ),
          );
        }

        // Mostrar mensaje si no hay perfiles disponibles
        if (_perfilesDisponibles.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.people_outline, size: 80, color: Colors.grey[400]),
                  const SizedBox(height: 24),
                  Text(
                    'No hay perfiles disponibles',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Colors.grey[700],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Crea más perfiles para poder chatear',
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: _cargarPerfiles,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Recargar'),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(8),
          itemCount: _perfilesDisponibles.length,
          itemBuilder: (context, index) {
            final perfil = _perfilesDisponibles[index];
            final perfilId = perfil['id'].toString();
            final mensajesNoLeidos = service.mensajesNoLeidos[perfilId] ?? 0;

            return Card(
              margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
              child: ListTile(
                leading: Stack(
                  children: [
                    CircleAvatar(
                      backgroundColor: Colors.blue[700],
                      child: Text(
                        (perfil['nombre'] as String? ?? 'U')
                            .substring(0, 1)
                            .toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                title: Text(
                  '${perfil['nombre'] ?? ''} ${perfil['apellido'] ?? ''}'
                      .trim(),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  perfil['rol']?.toString() ?? 'Usuario',
                  style: TextStyle(color: Colors.grey[600], fontSize: 12),
                ),
                trailing: mensajesNoLeidos > 0
                    ? Container(
                        padding: const EdgeInsets.all(6),
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          mensajesNoLeidos.toString(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      )
                    : const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ChatPage(
                        perfilId: perfilId,
                        perfilNombre:
                            '${perfil['nombre'] ?? ''} ${perfil['apellido'] ?? ''}'
                                .trim(),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildProfileScreen(perfil) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          CircleAvatar(
            radius: 64,
            child: Text(
              perfil != null &&
                      perfil.nombre.isNotEmpty &&
                      perfil.apellido.isNotEmpty
                  ? '${perfil.nombre[0]}${perfil.apellido[0]}'
                  : 'U',
              style: const TextStyle(fontSize: 48),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            perfil != null ? '${perfil.nombre} ${perfil.apellido}' : 'Usuario',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            perfil != null ? perfil.email : '',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.badge),
                  title: const Text('CI'),
                  subtitle: Text(perfil != null ? perfil.ci : ''),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.phone),
                  title: const Text('Teléfono'),
                  subtitle: Text(perfil?.telefono ?? 'No registrado'),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.location_on),
                  title: const Text('Dirección'),
                  subtitle: Text(perfil?.direccion ?? 'No registrada'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.lock),
                  title: const Text('Cambiar contraseña'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () {},
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.settings),
                  title: const Text('Configuración'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () {},
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _handleLogout,
              icon: const Icon(Icons.logout),
              label: const Text('Desvincular Dispositivo'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
