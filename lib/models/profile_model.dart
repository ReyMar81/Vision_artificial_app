class ProfileModel {
  final int id;
  final String ci;
  final String nombre;
  final String apellido;
  final String email;
  final String? telefono;
  final String? direccion;
  final String? fechaNacimiento;
  final String? fechaCreacion;
  final int userId;

  ProfileModel({
    required this.id,
    required this.ci,
    required this.nombre,
    required this.apellido,
    required this.email,
    this.telefono,
    this.direccion,
    this.fechaNacimiento,
    this.fechaCreacion,
    required this.userId,
  });

  factory ProfileModel.fromJson(Map<String, dynamic> json) {
    return ProfileModel(
      id: json['id'] ?? 0,
      ci: json['ci'] ?? '',
      nombre: json['nombre'] ?? '',
      apellido: json['apellido'] ?? '',
      email: json['email'] ?? '',
      telefono: json['telefono'],
      direccion: json['direccion'],
      fechaNacimiento: json['fecha_nacimiento'],
      fechaCreacion: json['fecha_creacion'],
      userId: json['user_id'] ?? 0,
    );
  }
}
