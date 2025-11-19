import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/notificaciones_service.dart';

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notificaciones'),
        actions: [
          Consumer<NotificacionesService>(
            builder: (context, service, child) {
              if (service.notificacionesNoLeidas > 0) {
                return TextButton.icon(
                  onPressed: () => service.marcarTodasComoLeidas(),
                  icon: const Icon(Icons.done_all, color: Colors.white),
                  label: const Text(
                    'Marcar todas',
                    style: TextStyle(color: Colors.white),
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          ),
          IconButton(
            icon: Icon(
              context.watch<NotificacionesService>().isConnected
                  ? Icons.wifi
                  : Icons.wifi_off,
            ),
            onPressed: () {
              final service = context.read<NotificacionesService>();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    service.isConnected
                        ? 'Conectado a notificaciones en tiempo real'
                        : 'Desconectado. Reconectando...',
                  ),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
          ),
        ],
      ),
      body: Consumer<NotificacionesService>(
        builder: (context, service, child) {
          if (service.notificaciones.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.notifications_none, size: 80, color: Colors.grey),
                  SizedBox(height: 16),
                  Text(
                    'No hay notificaciones',
                    style: TextStyle(fontSize: 18, color: Colors.grey),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async {
              // Forzar recarga de notificaciones desde el servicio
              await service.recargarNotificaciones();
            },
            child: ListView.builder(
              itemCount: service.notificaciones.length,
              itemBuilder: (context, index) {
                final notificacion = service.notificaciones[index];
                return _NotificacionItem(
                  notificacion: notificacion,
                  onTap: () {
                    if (!(notificacion['leida'] ?? false)) {
                      service.marcarComoLeida(notificacion['id']);
                    }
                    _mostrarDetalleNotificacion(context, notificacion);
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }

  void _mostrarDetalleNotificacion(
    BuildContext context,
    Map<String, dynamic> notificacion,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            _getIconoPorTipo(notificacion['tipo']),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                notificacion['titulo'] ?? 'Notificación',
                style: const TextStyle(fontSize: 18),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                notificacion['mensaje'] ?? '',
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 16),
              if (notificacion['metadata'] != null) ...[
                const Divider(),
                const Text(
                  'Información adicional:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 8),
                ..._buildMetadata(notificacion['metadata']),
              ],
              const SizedBox(height: 8),
              Text(
                notificacion['tiempo_transcurrido'] ?? '',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildMetadata(Map<String, dynamic> metadata) {
    return metadata.entries.map((entry) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${entry.key}: ',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            Expanded(
              child: Text(
                entry.value.toString(),
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }).toList();
  }

  Icon _getIconoPorTipo(String? tipo) {
    switch (tipo) {
      case 'alerta':
        return const Icon(Icons.warning, color: Colors.red);
      case 'deteccion':
        return const Icon(Icons.visibility, color: Colors.orange);
      case 'sistema':
        return const Icon(Icons.settings, color: Colors.blue);
      case 'camara':
        return const Icon(Icons.videocam, color: Colors.green);
      default:
        return const Icon(Icons.notifications, color: Colors.grey);
    }
  }
}

class _NotificacionItem extends StatelessWidget {
  final Map<String, dynamic> notificacion;
  final VoidCallback onTap;

  const _NotificacionItem({required this.notificacion, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final bool leida = notificacion['leida'] ?? false;
    final String tipo = notificacion['tipo'] ?? 'info';
    final String prioridad = notificacion['prioridad'] ?? 'normal';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      elevation: leida ? 0 : 2,
      color: leida ? Colors.grey[100] : Colors.white,
      child: ListTile(
        onTap: onTap,
        leading: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _getIconoPorTipo(tipo),
            if (!leida)
              Container(
                margin: const EdgeInsets.only(top: 4),
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Colors.blue,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
        title: Text(
          notificacion['titulo'] ?? 'Notificación',
          style: TextStyle(
            fontWeight: leida ? FontWeight.normal : FontWeight.bold,
            fontSize: 16,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              notificacion['mensaje'] ?? '',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: leida ? Colors.grey : Colors.black87),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                _getPrioridadChip(prioridad),
                const SizedBox(width: 8),
                Text(
                  notificacion['tiempo_transcurrido'] ?? '',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ],
        ),
        trailing: leida
            ? null
            : IconButton(
                icon: const Icon(Icons.check, color: Colors.blue),
                onPressed: () async {
                  final service = context.read<NotificacionesService>();
                  await service.marcarComoLeida(notificacion['id']);
                  // La UI se actualiza automáticamente por notifyListeners()
                },
              ),
        isThreeLine: true,
      ),
    );
  }

  Widget _getPrioridadChip(String prioridad) {
    Color color;
    IconData icon;

    switch (prioridad) {
      case 'critica':
        color = Colors.red;
        icon = Icons.priority_high;
        break;
      case 'alta':
        color = Colors.orange;
        icon = Icons.arrow_upward;
        break;
      case 'media':
        color = Colors.blue;
        icon = Icons.remove;
        break;
      case 'baja':
        color = Colors.green;
        icon = Icons.arrow_downward;
        break;
      default:
        color = Colors.grey;
        icon = Icons.info;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            prioridad.toUpperCase(),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Icon _getIconoPorTipo(String tipo) {
    switch (tipo) {
      case 'alerta':
        return const Icon(Icons.warning, color: Colors.red, size: 32);
      case 'deteccion':
        return const Icon(Icons.visibility, color: Colors.orange, size: 32);
      case 'sistema':
        return const Icon(Icons.settings, color: Colors.blue, size: 32);
      case 'camara':
        return const Icon(Icons.videocam, color: Colors.green, size: 32);
      default:
        return const Icon(Icons.notifications, color: Colors.grey, size: 32);
    }
  }
}
