import 'usuario.dart';

class CuentaUsuario {
  final String id;
  final String correo;
  final String nombre;
  final RolUsuario rol;
  final bool activo;

  const CuentaUsuario({
    required this.id,
    required this.correo,
    required this.nombre,
    required this.rol,
    required this.activo,
  });

  factory CuentaUsuario.desde(Map<String, dynamic> fila) => CuentaUsuario(
    id: fila['id'] as String,
    correo: (fila['correo'] as String?) ?? '',
    nombre: (fila['nombre'] as String?) ?? '',
    rol: RolUsuario.desde(fila['rol']),
    activo: (fila['activo'] as bool?) ?? true,
  );
}


