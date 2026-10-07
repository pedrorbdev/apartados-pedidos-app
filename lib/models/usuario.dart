import 'package:supabase_flutter/supabase_flutter.dart';


enum RolUsuario {
  vendedor,
  admin;


  static RolUsuario desde(Object? valor) => switch (valor) {
    'admin' => RolUsuario.admin,
    'vendedor' => RolUsuario.vendedor,
    _ => RolUsuario.vendedor,
  };
}

/// SPEC 22 §4.1. Quién está usando la app, ya sin dependencias de plataforma:
/// lo que viene de GoTrue se aplana acá una vez y el resto del código nunca ve
/// un `User` ni un mapa de metadatos.
///
/// El `nombre` sale de `user_metadata` y es un dato de perfil, no una autoridad:
/// lo puede escribir el propio usuario, y por eso vive ahí. El `rol`, en
/// cambio, sale de `app_metadata`, que solo escribe el rol de servicio (3.2).
class Usuario {
  final String id;
  final String correo;
  final String nombre;
  final RolUsuario rol;

  const Usuario({
    required this.id,
    required this.correo,
    required this.nombre,
    required this.rol,
  });

  /// El `User` de GoTrue → el tipo de la app.
  ///
  /// El `nombre` resuelve su cadena acá: `user_metadata['nombre']` →
  /// `app_metadata['nombre']` → `correo`. El último eslabón, `usuarioDemo`, no
  /// puede estar en un modelo —eso es de `sesion.dart`—, así que una sesión sin
  /// nombre y sin correo deja el `nombre` vacío y es el getter el que lo
  /// resuelve.
  factory Usuario.desde(User user) {
    final delPerfil = _texto(user.userMetadata, 'nombre');
    final deLaApp = _texto(user.appMetadata, 'nombre');
    final correo = user.email ?? '';
    return Usuario(
      id: user.id,
      correo: correo,
      nombre: delPerfil.isNotEmpty
          ? delPerfil
          : (deLaApp.isNotEmpty ? deLaApp : correo),
      rol: RolUsuario.desde(user.appMetadata['rol']),
    );
  }

  /// Un metadato es `dynamic` porque el panel no valida nada: solo se acepta un
  /// texto, y vacío se trata como ausente para que la cadena del nombre siga
  /// bajando al eslabón siguiente.
  static String _texto(Map<String, dynamic>? mapa, String clave) {
    final valor = mapa?[clave];
    return valor is String ? valor.trim() : '';
  }
}
