import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/cuenta_usuario.dart';
import '../models/usuario.dart';
import 'supabase_client.dart';
import 'usuarios_repository.dart';

class UsuariosSupabaseRepository implements UsuariosRepository {
  UsuariosSupabaseRepository({SupabaseClient? cliente})
    : _cliente = cliente ?? clienteSupabase;

  final SupabaseClient? _cliente;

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
    final respuesta = await cliente.rpc(
      'listar_usuarios',
      params: {
        'p_activo': activo,
        'p_rol': rol?.clave,
        'p_busqueda': busqueda,
      },
    );
    final lista = (respuesta as List).cast<Map<String, dynamic>>();
    return lista.map((e) => CuentaUsuario.desde(e)).toList();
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
        'p_id_usuario': id,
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
        'p_id_usuario': id,
        'p_activo': activo,
      },
    );
  }
}
