import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/notificaciones_service.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();

  // Filtros
  String? _selectedZona;
  String? _selectedTipo;
  String? _selectedPrioridad;
  String _selectedPeriodo = 'hoy'; // hoy, semana, mes, todos

  // Notificaciones ocultas localmente
  Set<int> _notificacionesOcultas = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _cargarNotificacionesOcultas();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _cargarNotificacionesOcultas() async {
    final prefs = await SharedPreferences.getInstance();
    final ocultas = prefs.getStringList('notificaciones_ocultas') ?? [];
    setState(() {
      _notificacionesOcultas = ocultas.map((e) => int.parse(e)).toSet();
    });
  }

  Future<void> _ocultarNotificacion(int id) async {
    final prefs = await SharedPreferences.getInstance();
    _notificacionesOcultas.add(id);
    await prefs.setStringList(
      'notificaciones_ocultas',
      _notificacionesOcultas.map((e) => e.toString()).toList(),
    );
    setState(() {});
  }

  List<Map<String, dynamic>> _filtrarNotificaciones(
    List<Map<String, dynamic>> notificaciones,
    bool soloNoLeidas,
  ) {
    var filtradas = notificaciones.where((n) {
      // Filtrar por tab
      if (soloNoLeidas) {
        if (n['leida'] == true) return false;
      } else {
        if (n['leida'] != true) return false;
      }

      // Filtrar ocultas
      if (_notificacionesOcultas.contains(n['id'])) return false;

      // Filtrar por búsqueda
      if (_searchController.text.isNotEmpty) {
        final texto = _searchController.text.toLowerCase();
        final titulo = (n['titulo'] ?? '').toString().toLowerCase();
        final mensaje = (n['mensaje'] ?? '').toString().toLowerCase();
        if (!titulo.contains(texto) && !mensaje.contains(texto)) {
          return false;
        }
      }

      // Filtrar por zona
      if (_selectedZona != null && n['zona'] != _selectedZona) {
        return false;
      }

      // Filtrar por tipo
      if (_selectedTipo != null && n['tipo'] != _selectedTipo) {
        return false;
      }

      // Filtrar por prioridad
      if (_selectedPrioridad != null && n['prioridad'] != _selectedPrioridad) {
        return false;
      }

      // Filtrar por período
      if (_selectedPeriodo != 'todos') {
        final fechaNotif = DateTime.tryParse(n['fecha_hora'] ?? '');
        if (fechaNotif != null) {
          final ahora = DateTime.now();
          final diferencia = ahora.difference(fechaNotif);

          switch (_selectedPeriodo) {
            case 'hoy':
              if (diferencia.inDays > 0) return false;
              break;
            case 'semana':
              if (diferencia.inDays > 7) return false;
              break;
            case 'mes':
              if (diferencia.inDays > 30) return false;
              break;
          }
        }
      }

      return true;
    }).toList();

    return filtradas;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notificaciones'),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(
              child: Consumer<NotificacionesService>(
                builder: (context, service, _) {
                  final noLeidas = service.notificacionesNoLeidas;
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.circle, size: 10, color: Colors.red),
                      const SizedBox(width: 8),
                      const Text('Nuevas'),
                      if (noLeidas > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.red,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '$noLeidas',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
            const Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.history, size: 18),
                  SizedBox(width: 8),
                  Text('Historial'),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: _mostrarFiltros,
          ),
          Consumer<NotificacionesService>(
            builder: (context, service, child) {
              if (_tabController.index == 0 &&
                  service.notificacionesNoLeidas > 0) {
                return TextButton.icon(
                  onPressed: () => service.marcarTodasComoLeidas(),
                  icon: const Icon(Icons.done_all, color: Colors.white),
                  label: const Text(
                    'Todas',
                    style: TextStyle(color: Colors.white),
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Barra de búsqueda
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Buscar por zona, cámara, tipo...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(25),
                ),
                filled: true,
                fillColor: Colors.grey[100],
              ),
              onChanged: (value) => setState(() {}),
            ),
          ),

          // Filtros activos
          if (_hayFiltrosActivos())
            Container(
              height: 50,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  if (_selectedPeriodo != 'hoy')
                    _buildChipFiltro(
                      'Período: ${_selectedPeriodo}',
                      () => setState(() => _selectedPeriodo = 'hoy'),
                    ),
                  if (_selectedZona != null)
                    _buildChipFiltro(
                      'Zona: $_selectedZona',
                      () => setState(() => _selectedZona = null),
                    ),
                  if (_selectedTipo != null)
                    _buildChipFiltro(
                      'Tipo: $_selectedTipo',
                      () => setState(() => _selectedTipo = null),
                    ),
                  if (_selectedPrioridad != null)
                    _buildChipFiltro(
                      'Prioridad: $_selectedPrioridad',
                      () => setState(() => _selectedPrioridad = null),
                    ),
                ],
              ),
            ),

          // Lista de notificaciones
          Expanded(
            child: Consumer<NotificacionesService>(
              builder: (context, service, child) {
                return TabBarView(
                  controller: _tabController,
                  children: [
                    // Tab: Nuevas (no leídas)
                    _buildListaNotificaciones(service, true),
                    // Tab: Historial (leídas)
                    _buildListaNotificaciones(service, false),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListaNotificaciones(
    NotificacionesService service,
    bool soloNoLeidas,
  ) {
    final notificacionesFiltradas = _filtrarNotificaciones(
      service.notificaciones,
      soloNoLeidas,
    );

    if (notificacionesFiltradas.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              soloNoLeidas
                  ? Icons.notifications_none
                  : Icons.check_circle_outline,
              size: 80,
              color: Colors.grey,
            ),
            const SizedBox(height: 16),
            Text(
              soloNoLeidas
                  ? 'No hay notificaciones nuevas'
                  : 'No hay historial',
              style: const TextStyle(fontSize: 18, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        await service.recargarNotificaciones();
      },
      child: ListView.builder(
        itemCount: notificacionesFiltradas.length,
        itemBuilder: (context, index) {
          final notificacion = notificacionesFiltradas[index];
          return Dismissible(
            key: Key('notif_${notificacion['id']}'),
            direction: DismissDirection.endToStart,
            background: Container(
              color: Colors.red,
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 16),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.delete_outline, color: Colors.white),
                  Text(
                    'Ocultar',
                    style: TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ],
              ),
            ),
            confirmDismiss: (direction) async {
              return await showDialog(
                context: context,
                builder: (BuildContext context) {
                  return AlertDialog(
                    title: const Text('Ocultar notificación'),
                    content: const Text(
                      '¿Deseas ocultar esta notificación? Solo se ocultará en tu dispositivo.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text('Cancelar'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        child: const Text('Ocultar'),
                      ),
                    ],
                  );
                },
              );
            },
            onDismissed: (direction) {
              _ocultarNotificacion(notificacion['id']);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Notificación ocultada')),
              );
            },
            child: _NotificacionItem(
              notificacion: notificacion,
              onTap: () {
                if (!(notificacion['leida'] ?? false)) {
                  service.marcarComoLeida(notificacion['id']);
                }
                _mostrarDetalleNotificacion(context, notificacion);
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildChipFiltro(String label, VoidCallback onDelete) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Chip(
        label: Text(label, style: const TextStyle(fontSize: 12)),
        deleteIcon: const Icon(Icons.close, size: 16),
        onDeleted: onDelete,
        backgroundColor: Colors.blue[50],
      ),
    );
  }

  bool _hayFiltrosActivos() {
    return _selectedPeriodo != 'hoy' ||
        _selectedZona != null ||
        _selectedTipo != null ||
        _selectedPrioridad != null;
  }

  void _mostrarFiltros() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          return Container(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Filtros',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _selectedPeriodo = 'hoy';
                          _selectedZona = null;
                          _selectedTipo = null;
                          _selectedPrioridad = null;
                        });
                        Navigator.pop(context);
                      },
                      child: const Text('Limpiar'),
                    ),
                  ],
                ),
                const Divider(),
                const SizedBox(height: 16),

                // Filtro de Período
                const Text(
                  'Período',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: ['hoy', 'semana', 'mes', 'todos'].map((periodo) {
                    return ChoiceChip(
                      label: Text(_getPeriodoLabel(periodo)),
                      selected: _selectedPeriodo == periodo,
                      onSelected: (selected) {
                        setModalState(() => _selectedPeriodo = periodo);
                        setState(() => _selectedPeriodo = periodo);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),

                // Filtro de Prioridad
                const Text(
                  'Prioridad',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: ['alta', 'media', 'baja'].map((prioridad) {
                    return FilterChip(
                      label: Text(prioridad.toUpperCase()),
                      selected: _selectedPrioridad == prioridad,
                      onSelected: (selected) {
                        setModalState(
                          () =>
                              _selectedPrioridad = selected ? prioridad : null,
                        );
                        setState(
                          () =>
                              _selectedPrioridad = selected ? prioridad : null,
                        );
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),

                // Filtro de Tipo
                const Text(
                  'Tipo de Alerta',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children:
                      [
                        'violencia',
                        'aglomeracion',
                        'intrusion',
                        'incendio',
                        'otro',
                      ].map((tipo) {
                        return FilterChip(
                          label: Text(_getTipoLabel(tipo)),
                          selected: _selectedTipo == tipo,
                          onSelected: (selected) {
                            setModalState(
                              () => _selectedTipo = selected ? tipo : null,
                            );
                            setState(
                              () => _selectedTipo = selected ? tipo : null,
                            );
                          },
                        );
                      }).toList(),
                ),
                const SizedBox(height: 24),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Aplicar Filtros'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _getPeriodoLabel(String periodo) {
    switch (periodo) {
      case 'hoy':
        return 'Hoy';
      case 'semana':
        return 'Esta semana';
      case 'mes':
        return 'Este mes';
      case 'todos':
        return 'Todos';
      default:
        return periodo;
    }
  }

  String _getTipoLabel(String tipo) {
    switch (tipo) {
      case 'violencia':
        return 'Violencia';
      case 'aglomeracion':
        return 'Aglomeración';
      case 'intrusion':
        return 'Intrusión';
      case 'incendio':
        return 'Incendio';
      case 'otro':
        return 'Otro';
      default:
        return tipo;
    }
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
              if (notificacion['zona'] != null) ...[
                Row(
                  children: [
                    const Icon(Icons.location_on, size: 16, color: Colors.grey),
                    const SizedBox(width: 4),
                    Text(
                      'Zona: ${notificacion['zona']}',
                      style: const TextStyle(fontSize: 14, color: Colors.grey),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              if (notificacion['camara_id'] != null) ...[
                Row(
                  children: [
                    const Icon(Icons.videocam, size: 16, color: Colors.grey),
                    const SizedBox(width: 4),
                    Text(
                      'Cámara: ${notificacion['camara_id']}',
                      style: const TextStyle(fontSize: 14, color: Colors.grey),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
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
      case 'violencia':
        return const Icon(Icons.warning, color: Colors.red);
      case 'aglomeracion':
        return const Icon(Icons.people, color: Colors.orange);
      case 'intrusion':
        return const Icon(Icons.person_search, color: Colors.red);
      case 'incendio':
        return const Icon(
          Icons.local_fire_department,
          color: Colors.deepOrange,
        );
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
                if (notificacion['zona'] != null) ...[
                  Icon(Icons.location_on, size: 12, color: Colors.grey[600]),
                  const SizedBox(width: 2),
                  Text(
                    notificacion['zona'],
                    style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    notificacion['tiempo_transcurrido'] ?? '',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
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
      case 'alta':
        color = Colors.red;
        icon = Icons.priority_high;
        break;
      case 'media':
        color = Colors.orange;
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
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 4),
          Text(
            prioridad.toUpperCase(),
            style: TextStyle(
              fontSize: 9,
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
      case 'violencia':
        return const Icon(Icons.warning, color: Colors.red, size: 32);
      case 'aglomeracion':
        return const Icon(Icons.people, color: Colors.orange, size: 32);
      case 'intrusion':
        return const Icon(Icons.person_search, color: Colors.red, size: 32);
      case 'incendio':
        return const Icon(
          Icons.local_fire_department,
          color: Colors.deepOrange,
          size: 32,
        );
      case 'sistema':
        return const Icon(Icons.settings, color: Colors.blue, size: 32);
      case 'camara':
        return const Icon(Icons.videocam, color: Colors.green, size: 32);
      default:
        return const Icon(Icons.notifications, color: Colors.grey, size: 32);
    }
  }
}
