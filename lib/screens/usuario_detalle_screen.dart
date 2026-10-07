import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/usuarios_repository.dart';
import '../models/cuenta_usuario.dart';
import '../models/usuario.dart';

import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart' show confirmarSalidaSinGuardar;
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

class _UsuarioDetalleScreenState extends State<UsuarioDetalleScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _clave = TextEditingController();
  late RolUsuario _rol;
  late bool _activo;
  bool _guardando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nombre.text = widget.cuenta.nombre;
    _rol = widget.cuenta.rol;
    _activo = widget.cuenta.activo;
    _nombre.addListener(_alEscribir);
    _clave.addListener(_alEscribir);
  }

  /// El `canPop` del `PopScope` se lee en el `build`, así que si nadie
  /// reconstruye al escribir, el sistema ve "sin cambios" y cierra sin avisar.
  /// Mismo acople que en el resto de los formularios del proyecto.
  void _alEscribir() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    _nombre.removeListener(_alEscribir);
    _clave.removeListener(_alEscribir);
    _nombre.dispose();
    _clave.dispose();
    super.dispose();
  }

  bool get _hayCambios {
    return _nombre.text != widget.cuenta.nombre ||
        _rol != widget.cuenta.rol ||
        _clave.text.isNotEmpty ||
        _activo != widget.cuenta.activo;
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
      Navigator.pop(context);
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
      Navigator.pop(context);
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
    final body = Stack(
      children: [
        Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  color: AppColors.alert.withValues(alpha: 0.1),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: AppColors.alert),
                  ),
                ),
              TextFormField(
                controller: _nombre,
                decoration: decoracionCampo('Nombre', Icons.person, reservaError: true),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'El nombre es obligatorio';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              const Text('Rol', style: TextStyle(fontWeight: FontWeight.w600)),
              // Desde Flutter 3.32 `groupValue`/`onChanged` viven en el grupo y
              // los `RadioListTile` solo declaran su `value`: sin el ancestro el
              // análisis acusa `deprecated_member_use`.
              RadioGroup<RolUsuario>(
                groupValue: _rol,
                onChanged: (v) => setState(() => _rol = v ?? RolUsuario.vendedor),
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
              const SizedBox(height: 12),
              TextFormField(
                controller: _clave,
                obscureText: true,
                decoration: decoracionCampo('Nueva contraseña (opcional)', Icons.lock,
                    reservaError: true),
                validator: (v) {
                  if (v == null || v.isEmpty) return null;
                  if (v.trim().length < 6) {
                    return 'La contraseña debe tener al menos 6 caracteres';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _guardando ? null : _guardar,
                child: const Text('Guardar'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _guardando ? null : _cambiarEstado,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _activo ? AppColors.alert : AppColors.primary,
                ),
                child: Text(_activo ? 'Desactivar' : 'Reactivar'),
              ),
            ],
          ),
        ),
        if (_guardando) const IndicadorGuardado(mensaje: 'Guardando...'),
      ],
    );
    return PopScope(
      canPop: !_hayCambios,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final salir = await confirmarSalidaSinGuardar(context);
        if (salir && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.cuenta.nombre),
        ),
        body: body,
      ),
    );
  }
}

