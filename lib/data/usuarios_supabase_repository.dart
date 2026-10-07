import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/cuenta_usuario.dart';
import '../models/usuario.dart';
import 'supabase_client.dart';
import 'usuarios_repository.dart';

class UsuariosSupabaseRepository implements UsuariosRepository {
  UsuariosSupabaseRepository({SupabaseClient? cliente})
    : _cliente = cliente ?? clienteSupabase;

  final SupabaseClient? _cliente;

  /// SPEC 23 §3.1 y §5: `listar_usuarios()` no toma parámetros, así que el
  /// cuerpo va vacío —mandarle `p_activo`/`p_rol`/`p_busqueda` hace que
  /// PostgREST no encuentre la función y responda 404 (PGRST202)— y los tres
  /// filtros se aplican en Dart. Es lo mismo que hace el mock, que es contra
  /// lo que se prueban las pantallas.
  @override
  Future<List<CuentaUsuario>> listarUsuarios({
    bool? activo,
    RolUsuario? rol,
    String? busqueda,
  }) async {
    final cliente = _cliente;
    if (cliente == null) {
      return [];
    }
    // `params: {}` y no sin parámetros: el SDK hace `jsonEncode(_body)`, así
    // que `null` mandaría el cuerpo literal `null`, y PostgREST solo resuelve
    // la función con un objeto —o sin cuerpo— por debajo.
    final respuesta = await cliente.rpc(
      'listar_usuarios',
      params: const <String, dynamic>{},
    );
    final lista = (respuesta as List).cast<Map<String, dynamic>>();
    var cuentas = lista.map(CuentaUsuario.desde).toList();
    if (activo != null) {
      cuentas = cuentas.where((c) => c.activo == activo).toList();
    }
    if (rol != null) {
      cuentas = cuentas.where((c) => c.rol == rol).toList();
    }
    final q = busqueda?.trim().toLowerCase();
    if (q != null && q.isNotEmpty) {
      cuentas = cuentas.where((c) {
        return c.nombre.toLowerCase().contains(q) ||
            c.correo.toLowerCase().contains(q) ||
            c.rol.label.toLowerCase().contains(q);
      }).toList();
    }
    return cuentas;
  }

  @override
  Future<void> crearUsuario({
    required String nombre,
    required String correo,
    required String rol,
    required String clave,
  }) async {
    final cliente = _cliente;
    if (cliente == null) {
      return;
    }
    await cliente.rpc(
      'crear_usuario',
      params: {
        'p_nombre': nombre,
        'p_correo': correo,
        'p_rol': rol,
        'p_clave': clave,
      },
    );
  }

  @override
  Future<void> actualizarUsuario({
    required String id,
    required String nombre,
    required String rol,
    String? clave,
  }) async {
    final cliente = _cliente;
    if (cliente == null) {
      return;
    }
    await cliente.rpc(
      'actualizar_usuario',
      params: {
        'p_id': id,
        'p_nombre': nombre,
        'p_rol': rol,
        'p_clave': clave,
      },
    );
  }

  @override
  Future<void> cambiarEstadoUsuario({
    required String id,
    required bool activo,
  }) async {
    final cliente = _cliente;
    if (cliente == null) {
      return;
    }
    await cliente.rpc(
      'cambiar_estado_usuario',
      params: {
        'p_id': id,
        'p_activo': activo,
      },
    );
  }
}
