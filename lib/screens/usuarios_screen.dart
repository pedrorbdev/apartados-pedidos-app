import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/usuarios_repository.dart';
import '../models/cuenta_usuario.dart';

import '../widgets/estado_supabase.dart';

import 'nuevo_usuario_screen.dart';
import 'usuario_detalle_screen.dart';
import '../theme/app_colors.dart';

class UsuariosScreen extends StatefulWidget {
  const UsuariosScreen({super.key, required this.repositorio});

  final UsuariosRepository repositorio;

  @override
  State<UsuariosScreen> createState() => _UsuariosScreenState();
}

class _UsuariosScreenState extends State<UsuariosScreen> {
  List<CuentaUsuario> _todos = [];
  List<CuentaUsuario> _filtrados = [];
  bool _cargando = true;
  String? _error;
  final _buscador = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cargar();
    _buscador.addListener(_filtrar);
  }

  @override
  void dispose() {
    _buscador.removeListener(_filtrar);
    _buscador.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final lista = await widget.repositorio.listarUsuarios();
      setState(() {
        _todos = lista;
        _filtrar();
        _cargando = false;
      });
    } on PostgrestException catch (e) {
      setState(() {
        _error = e.message;
        _cargando = false;
      });
    } catch (_) {
      setState(() {
        _error = 'No se pudieron cargar los usuarios.';
        _cargando = false;
      });
    }
  }

  void _filtrar() {
    final query = _buscador.text.toLowerCase().trim();
    if (query.isEmpty) {
      _filtrados = List.from(_todos);
    } else {
      _filtrados = _todos.where((u) {
        return u.nombre.toLowerCase().contains(query) ||
            u.correo.toLowerCase().contains(query) ||
            u.rol.label.toLowerCase().contains(query);
      }).toList();
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }
    if (_error != null) {
      return LecturaFallida(
        que: 'los usuarios',
        detalle: _error,
        onReintentar: _cargar,
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Usuarios'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(kToolbarHeight + 4),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: TextField(
              controller: _buscador,
              decoration: const InputDecoration(
                hintText: 'Buscar usuario',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
        ),
      ),
      body: ListView.builder(
        itemCount: _filtrados.length,
        itemBuilder: (context, i) {
          final u = _filtrados[i];
          return ListTile(
            title: Text(u.nombre, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(u.correo),
                Text(u.rol.label),
              ],
            ),
            trailing: Chip(
              label: Text(u.activo ? 'Activo' : 'Inactivo'),
              backgroundColor: Colors.grey.shade200,
            ),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => UsuarioDetalleScreen(
                    repositorio: widget.repositorio,
                    cuenta: u,
                  ),
                ),
              );
              await _cargar();
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => NuevoUsuarioScreen(repositorio: widget.repositorio),
            ),
          );
          await _cargar();
        },
        icon: const Icon(Icons.person_add),
        label: const Text('Nuevo usuario'),
      ),
    );
  }
}

