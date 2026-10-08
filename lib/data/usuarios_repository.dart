import '../models/cuenta_usuario.dart';
import '../models/usuario.dart';

/// Contrato para listar y gestionar cuentas de usuario.
abstract class UsuariosRepository {
  Future<List<CuentaUsuario>> listarUsuarios({
    bool? activo,
    RolUsuario? rol,
    String? busqueda,
  });
  Future<void> crearUsuario({
    required String nombre,
    required String correo,
    required String rol,
    required String clave,
  });
  Future<void> actualizarUsuario({
    required String id,
    required String nombre,
    required String rol,
    String? clave,
  });
  Future<void> cambiarEstadoUsuario({
    required String id,
    required bool activo,
  });
}

class UsuariosMockRepository implements UsuariosRepository {
  final List<CuentaUsuario> _cuentas = [];

  @override
  Future<List<CuentaUsuario>> listarUsuarios({
    bool? activo,
    RolUsuario? rol,
    String? busqueda,
  }) async {
    var lista = List<CuentaUsuario>.from(_cuentas);
    if (activo != null) {
      lista = lista.where((c) => c.activo == activo).toList();
    }
    if (rol != null) {
      lista = lista.where((c) => c.rol == rol).toList();
    }
    if (busqueda != null && busqueda.trim().isNotEmpty) {
      final q = busqueda.trim().toLowerCase();
      lista = lista.where((c) {
        return c.nombre.toLowerCase().contains(q) ||
            c.correo.toLowerCase().contains(q) ||
            c.rol.label.toLowerCase().contains(q);
      }).toList();
    }
    return List.unmodifiable(lista);
  }

  @override
  Future<void> crearUsuario({
    required String nombre,
    required String correo,
    required String rol,
    required String clave,
  }) async {
    _cuentas.add(
      CuentaUsuario(
        id: 'mock-${_cuentas.length + 1}',
        correo: correo,
        nombre: nombre,
        rol: RolUsuario.desde(rol),
        activo: true,
      ),
    );
  }

  @override
  Future<void> actualizarUsuario({
    required String id,
    required String nombre,
    required String rol,
    String? clave,
  }) async {
    final idx = _cuentas.indexWhere((c) => c.id == id);
    if (idx >= 0) {
      final vieja = _cuentas[idx];
      _cuentas[idx] = CuentaUsuario(
        id: vieja.id,
        correo: vieja.correo,
        nombre: nombre,
        rol: RolUsuario.desde(rol),
        activo: vieja.activo,
      );
    }
  }

  @override
  Future<void> cambiarEstadoUsuario({
    required String id,
    required bool activo,
  }) async {
    final idx = _cuentas.indexWhere((c) => c.id == id);
    if (idx >= 0) {
      final vieja = _cuentas[idx];
      _cuentas[idx] = CuentaUsuario(
        id: vieja.id,
        correo: vieja.correo,
        nombre: vieja.nombre,
        rol: vieja.rol,
        activo: activo,
      );
    }
  }
}
