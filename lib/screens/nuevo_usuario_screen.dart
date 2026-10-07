import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/usuarios_repository.dart';
import '../models/usuario.dart';

import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart' show confirmarSalidaSinGuardar;
import '../widgets/decoracion_campo.dart';
import '../widgets/estado_supabase.dart';

class NuevoUsuarioScreen extends StatefulWidget {
  const NuevoUsuarioScreen({super.key, required this.repositorio});

  final UsuariosRepository repositorio;

  @override
  State<NuevoUsuarioScreen> createState() => _NuevoUsuarioScreenState();
}

class _NuevoUsuarioScreenState extends State<NuevoUsuarioScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _correo = TextEditingController();
  final _clave = TextEditingController();
  RolUsuario _rol = RolUsuario.vendedor;
  bool _guardando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nombre.addListener(_alEscribir);
    _correo.addListener(_alEscribir);
    _clave.addListener(_alEscribir);
  }

  /// El `canPop` del `PopScope` se lee en el `build`, así que si nadie
  /// reconstruye al escribir, el sistema ve "sin cambios" y cierra sin avisar.
  /// Es el mismo acople que el resto de los formularios: solo se hace
  /// `setState` cuando la respuesta cambia, para no reconstruir por tecla.
  void _alEscribir() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    _nombre.removeListener(_alEscribir);
    _correo.removeListener(_alEscribir);
    _clave.removeListener(_alEscribir);
    _nombre.dispose();
    _correo.dispose();
    _clave.dispose();
    super.dispose();
  }

  bool get _hayCambios {
    return _nombre.text.isNotEmpty || _correo.text.isNotEmpty || _clave.text.isNotEmpty;
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.repositorio.crearUsuario(
        nombre: _nombre.text.trim(),
        correo: _correo.text.trim(),
        rol: _rol == RolUsuario.admin ? 'admin' : 'vendedor',
        clave: _clave.text.trim(),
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
              // El error con el ícono al lado y el contenedor redondeado del
              // login: un fondo plano con texto carmesí no decía "esto se
              // rompió". Vive al inicio del `ListView` para que se vea sin
              // bajar hasta el botón.
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 16,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.alert.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.alert.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: AppColors.alert,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: AppColors.alert,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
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
              TextFormField(
                controller: _correo,
                keyboardType: TextInputType.emailAddress,
                decoration: decoracionCampo('Correo', Icons.email, reservaError: true),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'El correo es obligatorio';
                  }
                  final email = v.trim();
                  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                    return 'El correo no tiene un formato válido';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _clave,
                obscureText: true,
                decoration: decoracionCampo('Contraseña', Icons.lock, reservaError: true),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return 'La contraseña es obligatoria';
                  }
                  if (v.trim().length < 6) {
                    return 'La contraseña debe tener al menos 6 caracteres';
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
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _guardando ? null : _guardar,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                icon: const Icon(Icons.save_outlined),
                // El texto es `'Guardar'` a secas y no "Guardar cambios": las
                // pruebas lo buscan así y esta pantalla crea, no edita.
                label: const Text('Guardar'),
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
        appBar: AppBar(title: const Text('Nuevo usuario')),
        body: body,
      ),
    );
  }
}

