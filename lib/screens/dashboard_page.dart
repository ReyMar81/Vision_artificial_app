import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../services/notificaciones_service.dart';
import 'notifications_page.dart';

class DashboardPage extends StatefulWidget {
  final AuthService authService;

  const DashboardPage({super.key, required this.authService});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _connectNotificaciones();
  }

  Future<void> _connectNotificaciones() async {
    // Conectar al servicio de notificaciones si hay sesión activa
    if (widget.authService.isAuthenticated &&
        widget.authService.token != null) {
      try {
        final notificacionesService = context.read<NotificacionesService>();
        if (!notificacionesService.isConnected) {
          await notificacionesService.connect(
            widget.authService.perfil!.id.toString(),
            widget.authService.token!,
          );
          debugPrint(
            '✅ Conectado al servicio de notificaciones desde Dashboard',
          );
        }
      } catch (e) {
        debugPrint('❌ Error conectando notificaciones: $e');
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
      // Desconectar servicio de notificaciones
      final notificacionesService = context.read<NotificacionesService>();
      notificacionesService.disconnect();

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
    final messages = [
      {
        'sender': 'Admin',
        'message': '¿Cómo va el turno?',
        'time': '10:30',
        'isMe': false,
      },
      {
        'sender': 'Yo',
        'message': 'Todo tranquilo por ahora',
        'time': '10:32',
        'isMe': true,
      },
      {
        'sender': 'Admin',
        'message': 'Perfecto, mantente atento',
        'time': '10:33',
        'isMe': false,
      },
      {'sender': 'Yo', 'message': 'Entendido', 'time': '10:35', 'isMe': true},
    ];

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: messages.length,
            itemBuilder: (context, index) {
              final msg = messages[index];
              final isMe = msg['isMe'] as bool;
              return Align(
                alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.7,
                  ),
                  decoration: BoxDecoration(
                    color: isMe ? Colors.blue : Colors.grey[300],
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!isMe)
                        Text(
                          msg['sender'] as String,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isMe ? Colors.white : Colors.black87,
                            fontSize: 12,
                          ),
                        ),
                      Text(
                        msg['message'] as String,
                        style: TextStyle(
                          color: isMe ? Colors.white : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        msg['time'] as String,
                        style: TextStyle(
                          fontSize: 10,
                          color: isMe ? Colors.white70 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            boxShadow: [
              BoxShadow(
                // ignore: deprecated_member_use
                color: Colors.black.withOpacity(0.1),
                blurRadius: 4,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Escribe un mensaje...',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.send),
                onPressed: () {},
                color: Colors.blue,
              ),
            ],
          ),
        ),
      ],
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
