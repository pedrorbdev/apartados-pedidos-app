import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/usuarios_repository.dart';
import '../models/cuenta_usuario.dart';
import '../models/usuario.dart';

import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart';
import '../widgets/decoracion_campo.dart';
import '../widgets/dialogo_confirmacion.dart';
import '../widgets/estado_supabase.dart';

class UsuarioDetalleScreen extends StatefulWidget {
  const UsuarioDetalleScreen({
    super.key,
    required this.repositorio,
    required this.cuenta,
  });

  final UsuariosRepository repositorio;
  final CuentaUsuario cuenta;

  @override
  State<UsuarioDetalleScreen> createState() => _UsuarioDetalleScreenState();
}

class _UsuarioDetalleScreenState extends State<UsuarioDetalleScreen>
    with ConfirmarSalida {
  final _formKey = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _clave = TextEditingController();
  late RolUsuario _rol;
  late bool _activo;
  bool _guardando = false;
  String? _error;

  /// El nombre con el que entró la pantalla. Lo inicial en `hayCambios` se
  /// compara contra esto, no contra un valor capturado en `initState` aparte.
  late final String _nombreInicial = widget.cuenta.nombre;

  /// Hay texto distinto del que trajo la cuenta. El `canPop` del `Form` se lee
  /// en cada `build`, así que el listener solo hace `setState` cuando la
  /// respuesta cambia: igual que en los otros detalles, sin reconstruir por
  /// tecla (SPEC 17).
  bool _camposModificados = false;

  @override
  bool get hayCambios =>
      _camposModificados ||
      _rol != widget.cuenta.rol ||
      _activo != widget.cuenta.activo;

  @override
  void initState() {
    super.initState();
    _nombre.text = widget.cuenta.nombre;
    _rol = widget.cuenta.rol;
    _activo = widget.cuenta.activo;
    _nombre.addListener(_alEscribir);
    _clave.addListener(_alEscribir);
  }

  void _alEscribir() {
    final modificados =
        _nombre.text != _nombreInicial || _clave.text.isNotEmpty;
    if (modificados != _camposModificados) {
      setState(() => _camposModificados = modificados);
    }
  }

  @override
  void dispose() {
    _nombre.removeListener(_alEscribir);
    _clave.removeListener(_alEscribir);
    _nombre.dispose();
    _clave.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.repositorio.actualizarUsuario(
        id: widget.cuenta.id,
        nombre: _nombre.text.trim(),
        rol: _rol == RolUsuario.admin ? 'admin' : 'vendedor',
        clave: _clave.text.trim().isEmpty ? null : _clave.text.trim(),
      );
      if (!mounted) return;
      // La salida va por el mixin: levanta el candado del `Form` y recién
      // entonces pop, para que el cierre nunca se pelee con `canPop`.
      await popRoute();
    } on PostgrestException catch (e) {
      setState(() {
        _guardando = false;
        _error = e.message;
      });
    } catch (_) {
      setState(() {
        _guardando = false;
        _error = 'No se pudo guardar. Revisá la conexión e intentá de nuevo.';
      });
    }
  }

  Future<void> _cambiarEstado() async {
    final confirmar = await confirmarAccion(
      context,
      titulo: _activo ? '¿Desactivar usuario?' : '¿Reactivar usuario?',
      mensaje: _activo
          ? 'El usuario no podrá iniciar sesión mientras esté desactivado.'
          : 'El usuario podrá iniciar sesión nuevamente.',
      textoConfirmar: _activo ? 'Desactivar' : 'Reactivar',
      icono: _activo ? Icons.block : Icons.check_circle,
      color: _activo ? AppColors.alert : AppColors.primary,
    );
    if (confirmar != true) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.repositorio.cambiarEstadoUsuario(
        id: widget.cuenta.id,
        activo: !_activo,
      );
      if (!mounted) return;
      await popRoute();
    } on PostgrestException catch (e) {
      setState(() {
        _guardando = false;
        _error = e.message;
      });
    } catch (_) {
      setState(() {
        _guardando = false;
        _error = 'No se pudo guardar. Revisá la conexión e intentá de nuevo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.cuenta.nombre),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(child: _EstadoBadge(activo: _activo)),
          ),
        ],
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              canPop: popScopeCanPop,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              onPopInvokedWithResult: onPopInvoked,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ...[
                    _avisoError(),
                    const SizedBox(height: 16),
                  ],
                  _CuentaCard(cuenta: widget.cuenta, activo: _activo),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _nombre,
                    decoration: decoracionCampo(
                      'Nombre',
                      Icons.person,
                      reservaError: true,
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'El nombre es obligatorio';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Rol',
                    style: TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  // Desde Flutter 3.32 `groupValue`/`onChanged` viven en el
                  // grupo y los `RadioListTile` solo declaran su `value`: sin
                  // el ancestro el análisis acusa `deprecated_member_use`.
                  RadioGroup<RolUsuario>(
                    groupValue: _rol,
                    onChanged: (v) =>
                        setState(() => _rol = v ?? RolUsuario.vendedor),
                    child: const Column(
                      children: [
                        RadioListTile<RolUsuario>(
                          title: Text('Trabajador'),
                          value: RolUsuario.vendedor,
                        ),
                        RadioListTile<RolUsuario>(
                          title: Text('Administrador'),
                          value: RolUsuario.admin,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _clave,
                    obscureText: true,
                    decoration: decoracionCampo(
                      'Nueva contraseña (opcional)',
                      Icons.lock,
                      reservaError: true,
                    ),
                    validator: (v) {
                      if (v == null || v.isEmpty) return null;
                      if (v.trim().length < 6) {
                        return 'La contraseña debe tener al menos 6 caracteres';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _guardando ? null : _guardar,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Guardar cambios'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _guardando ? null : _cambiarEstado,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _activo
                          ? AppColors.alert
                          : AppColors.primary,
                      side: BorderSide(
                        color: _activo ? AppColors.alert : AppColors.primary,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: Icon(_activo ? Icons.block : Icons.check_circle),
                    label: Text(_activo ? 'Desactivar' : 'Reactivar'),
                  ),
                ],
              ),
            ),
          ),
          if (_guardando) const IndicadorGuardado(mensaje: 'Guardando...'),
        ],
      ),
    );
  }

  /// El error con el ícono al lado, mismo contenedor redondeado que el del
  /// login: un fondo plano con texto carmesí no decía "esto se rompió".
  Widget _avisoError() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.alert.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.alert.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.alert, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _error!,
              style: const TextStyle(color: AppColors.alert, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}

class _CuentaCard extends StatelessWidget {
  const _CuentaCard({required this.cuenta, required this.activo});

  final CuentaUsuario cuenta;
  final bool activo;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    cuenta.nombre,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                ),
                _EstadoChip(activo: activo),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.mail_outline,
                  size: 16,
                  color: AppColors.text,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    cuenta.correo,
                    style: const TextStyle(color: AppColors.text),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.badge_outlined,
                  size: 16,
                  color: AppColors.text,
                ),
                const SizedBox(width: 4),
                Text(
                  cuenta.rol.label,
                  style: const TextStyle(color: AppColors.text),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EstadoChip extends StatelessWidget {
  const _EstadoChip({required this.activo});

  final bool activo;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: activo ? AppColors.secondary : AppColors.alert,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        activo ? 'Activo' : 'Inactivo',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class _EstadoBadge extends StatelessWidget {
  const _EstadoBadge({required this.activo});

  final bool activo;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: activo ? AppColors.secondary : AppColors.alert,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        activo ? 'Activo' : 'Inactivo',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
