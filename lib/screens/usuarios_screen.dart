import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/usuarios_repository.dart';
import '../models/cuenta_usuario.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/barra_inferior.dart';
import '../widgets/estado_supabase.dart';
import '../widgets/filtro_lista.dart';

import 'nuevo_usuario_screen.dart';
import 'usuario_detalle_screen.dart';

class UsuariosScreen extends StatefulWidget {
  const UsuariosScreen({
    super.key,
    required this.repositorio,
    this.indiceActual = 0,
  });

  /// SPEC 23: la lista no sabe de dónde vienen los usuarios. El shell (o la
  /// prueba) le pasa la fuente, igual que en los otros módulos.
  final UsuariosRepository repositorio;

  /// Cuál de los cuatro tabs del shell estaba activo cuando esta pantalla se
  /// empujó encima: su barra lo marca como activo, porque Usuarios no es un
  /// quinto destino (SPEC 23 §4). 0 —Inicio— cuando corre suelta, que es lo
  /// que hacen las pruebas.
  final int indiceActual;

  @override
  State<UsuariosScreen> createState() => _UsuariosScreenState();
}

class _UsuariosScreenState extends State<UsuariosScreen> {
  final TextEditingController _buscador = TextEditingController();

  late final FiltroLista<CuentaUsuario> _filtro = FiltroLista(
    _calcularFiltrados,
  );

  /// Los usuarios ya cargados, o `null` mientras la fuente responde. La lista
  /// no se pinta hasta entonces: con Supabase el primer frame no tiene nada.
  List<CuentaUsuario>? _usuarios;

  /// Por qué no se pudieron leer, o `null`. Sin esto `_usuarios == null` no
  /// distingue "todavía no respondió" de "no va a volver a responder", y la
  /// pantalla queda girando el indicador para siempre.
  Object? _error;

  /// SPEC 17: el buscador solo cambia cuando el texto pasa de vacío a con
  /// texto —el botón de limpiar—, así que se guardan las dos versiones en vez
  /// de construirlo en cada tecla. El texto vive en [_buscador].
  ({bool hayTexto, Widget campo})? _campoBusqueda;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _buscador.dispose();
    super.dispose();
  }

  /// Recarga desde la fuente. Cada alta o edición vuelve a pasar por aquí, en
  /// vez de parchear la lista en memoria: en red lo que vale es lo que quedó
  /// guardado, con el id que le puso la base.
  ///
  /// No vacía la lista cuando falla: después de un regreso del detalle con la
  /// red caída, lo ya cargado sigue siendo mejor que un spinner, y el panel de
  /// reintento se pinta encima igual.
  Future<void> _cargar() async {
    try {
      final usuarios = await widget.repositorio.listarUsuarios();
      // Cerrar la pantalla (atrás) mientras la lectura sigue en el aire es
      // normal: sin esta guarda el `setState` posterior revienta con
      // "setState() called after dispose()" y mata la app en release.
      if (!mounted) return;
      setState(() {
        _usuarios = usuarios;
        _error = null;
      });
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'No se pudieron cargar los usuarios.');
    }
  }

  List<CuentaUsuario> _calcularFiltrados() {
    final query = _buscador.text.toLowerCase().trim();
    return (_usuarios ?? const <CuentaUsuario>[]).where((u) {
      return query.isEmpty ||
          u.nombre.toLowerCase().contains(query) ||
          u.correo.toLowerCase().contains(query) ||
          u.rol.label.toLowerCase().contains(query);
    }).toList();
  }

  Future<void> _abrirDetalle(CuentaUsuario cuenta) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => UsuarioDetalleScreen(
          repositorio: widget.repositorio,
          cuenta: cuenta,
        ),
      ),
    );
    if (!mounted) return;
    await _cargar();
  }

  Future<void> _abrirAlta() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NuevoUsuarioScreen(repositorio: widget.repositorio),
      ),
    );
    if (!mounted) return;
    await _cargar();
  }

  /// Tocar un tab cierra Usuarios y deja el índice elegido como resultado de
  /// la ruta: el shell es el dueño del tab y aplica el cambio al cerrar, para
  /// que esta pantalla —que solo es huésped— no le pise el estado. Con la
  /// pantalla suelta, sin shell atrás, no hay dónde volver y el toque no hace
  /// nada.
  void _salirConIndice(int indice) {
    if (!Navigator.canPop(context)) {
      return;
    }
    Navigator.pop(context, indice);
  }

  @override
  Widget build(BuildContext context) {
    _filtro.refiltrar();
    final filtrados = _filtro.items;

    // El único estado que gira: la primera lectura. Una recarga posterior no
    // borra lo que ya se ve —por eso el indicador es solo de arranque—, así
    // que volver del detalle no deja la pantalla vacía.
    final cargando = _usuarios == null && _error == null;

    // El `Scaffold` y el `AppBar` están en los tres estados y no solo con la
    // lista: como esta pantalla se empuja sobre el shell (SPEC 23 §4), sin su
    // barra no hay flecha de atrás durante la carga ni en el fallo de lectura.
    return Scaffold(
      appBar: AppBar(title: const Text('Usuarios')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: _construirBuscador(),
          ),
          Expanded(
            child: _error != null
                ? LecturaFallida(
                    que: 'los usuarios',
                    detalle: '$_error',
                    onReintentar: _cargar,
                  )
                : cargando
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  )
                : filtrados.isEmpty
                ? const _EmptyState()
                : _filtro.pintar(_construirLista),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        // Su tag propio, como los de la barra: sin él el `HeroController` le
        // pondría el de la FAB por defecto y dos instancias de la pantalla
        // serían un "multiple heroes that share the same tag".
        heroTag: 'fab-usuarios',
        onPressed: _abrirAlta,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        tooltip: 'Nuevo usuario',
        icon: const Icon(Icons.person_add),
        label: const Text('Nuevo usuario'),
      ),
      // La copia de la barra del shell: esta pantalla se empuja encima y tapa
      // la de abajo, así que sin la suya no hay forma de saltar a otro módulo
      // sin volver atrás primero. Al toque se cierra devolviendo el índice
      // elegido, y el shell —dueño del tab— aplica el cambio.
      bottomNavigationBar: BarraInferior(
        indiceActual: widget.indiceActual,
        onSeleccionarIndice: _salirConIndice,
      ),
    );
  }

  Widget _construirBuscador() {
    final hayTexto = _buscador.text.isNotEmpty;
    final cache = _campoBusqueda;
    if (cache != null && cache.hayTexto == hayTexto) {
      return cache.campo;
    }
    final campo = TextField(
      controller: _buscador,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: 'Buscar usuario',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: hayTexto
            ? IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _buscador.clear();
                  setState(() {});
                },
              )
            : null,
        border: bordeBusqueda,
        enabledBorder: bordeBusqueda,
        focusedBorder: bordeBusquedaFoco,
      ),
    );
    _campoBusqueda = (hayTexto: hayTexto, campo: campo);
    return campo;
  }

  Widget _construirLista(List<CuentaUsuario> items) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      itemCount: items.length,
      itemBuilder: (context, index) => _UsuarioCard(
        cuenta: items[index],
        onTap: _abrirDetalle,
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_off, size: 48, color: AppColors.text),
          SizedBox(height: 8),
          Text(
            'Sin resultados',
            style: TextStyle(
              color: AppColors.text,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _UsuarioCard extends StatelessWidget {
  const _UsuarioCard({required this.cuenta, required this.onTap});

  final CuentaUsuario cuenta;
  final ValueChanged<CuentaUsuario> onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onTap(cuenta),
      borderRadius: BorderRadius.circular(12),
      child: Card(
        elevation: 0,
        color: Colors.white,
        margin: const EdgeInsets.only(bottom: 12),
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
                        color: AppColors.secondary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  _EstadoChip(activo: cuenta.activo),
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
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      cuenta.correo,
                      style: const TextStyle(color: AppColors.text),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(
                    Icons.badge_outlined,
                    size: 16,
                    color: AppColors.text,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    cuenta.rol.label,
                    style: const TextStyle(color: AppColors.text),
                  ),
                ],
              ),
            ],
          ),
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
