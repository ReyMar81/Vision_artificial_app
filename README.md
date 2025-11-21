# Vision Artificial App

App móvil Flutter para sistema de videovigilancia con IA.

## Configuración de Entornos

### 📝 Archivo a modificar: `lib/config/app_constants.dart`

**Local (desarrollo):**

```dart
const String apiBaseUrl = 'http://192.168.0.15:8000/api';
```

**Producción (AWS EC2):**

```dart
const String apiBaseUrl = 'http://54.160.50.19:8000/api';
```

**Producción (DigitalOcean):**

```dart
const String apiBaseUrl = 'http://143.110.228.171/api';
```

---

### 🔌 WebSocket (para notificaciones/chat)

Cambiar URL en el servicio de WebSocket según el entorno:

**Local:**

```dart
Uri.parse('ws://192.168.0.15:8000/ws/notificaciones/$perfilId/')
```

**Producción:**

```dart
Uri.parse('ws://54.160.50.19:8000/ws/notificaciones/$perfilId/')
```

---

## Getting Started

Para ejecutar el proyecto:

```bash
flutter pub get
flutter run
```
