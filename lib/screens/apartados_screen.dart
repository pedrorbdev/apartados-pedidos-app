import 'package:flutter/material.dart';

import '../data/apartados_repository.dart';
import '../models/apartado.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/estado_supabase.dart';
import '../widgets/filtro_lista.dart';
import '../widgets/validacion_pedido.dart';
import 'apartado_detalle_screen.dart';
import 'historial_apartados_screen.dart';
import 'nuevo_apartado_screen.dart';

class ApartadosScreen extends StatefulWidget {
  const ApartadosScreen({
    super.key,
    this.repositorio = const ApartadosMockRepository(),
  });

  /// SPEC 19: la lista no sabe de dónde vienen los apartados. El default es la
  /// fuente en memoria para que una pantalla abierta sin `main()` —las
  /// pruebas— siga teniendo datos.
  final ApartadosRepository repositorio;

  @override
  State<ApartadosScreen> createState() => _ApartadosScreenState();
}

class _ApartadosScreenState extends State<ApartadosScreen> {
  final TextEditingController _searchController = TextEditingController();
  ApartadoEstado? _estadoSeleccionado;
  DateTimeRange? _rangoFechas;

  late final FiltroLista<Apartado> _filtro = FiltroLista(_calcularFiltrados);

  /// Los apartados ya cargados, o `null` mientras la fuente responde. La lista no
  /// se pinta hasta entonces: con Supabase el primer frame no tiene nada.
  List<Apartado>? _apartados;

  /// SPEC 19. Por qué no se pudieron leer, o `null`. Sin esto `_apartados == null`
  /// no distingue "todavía no respondió" de "no va a responder", y la pantalla
  /// queda girando el indicador para siempre.
  Object? _error;

  /// SPEC 19. Hay una escritura en vuelo y el velo está puesto. Deliberadamente
  /// aparte de `_apartados == null`: uno es el primer read —la pantalla entera se
  /// reemplaza por el indicador— y este es un alta o una edición que ya se está
  /// viendo y solo tiene que dejar de aceptar toques.
  bool _guardando = false;

  /// SPEC 17: el buscador solo cambia cuando el texto pasa de vacío a con texto
  /// o al revés —el botón de limpiar—, así que se guardan las dos versiones en
  /// vez de construirlo en cada tecla. El texto vive en [_searchController].
  ({bool hayTexto, Widget campo})? _buscador;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Recarga desde la fuente. Cada alta o edición vuelve a pasar por aquí, en
  /// vez de parchear la lista en memoria, porque en red lo que vale es lo que
  /// quedó guardado —con su uuid y con los productos y abonos que le armó la
  /// base— y no lo que el formulario dejó en la pantalla.
  ///
  /// No propaga el error: lo deja en [_error] para que la pantalla muestre el
  /// panel de reintento. También tira la lista vieja cuando falla, porque
  /// después de una escritura que no llegó a la base lo que se ve en pantalla
  /// ya no es lo que hay en Supabase.
  Future<void> _cargar() async {
    try {
      final apartados = await widget.repositorio.listar();
      if (!mounted) return;
      setState(() {
        _apartados = apartados;
        _error = null;
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _apartados = null;
        _error = e;
      });
    }
  }

  /// Escribe en la base con el velo puesto y después recarga, pase lo que pase.
  ///
  /// Recarga aunque la escritura haya fallado: si el alta entró y la lectura no,
  /// el panel de reintento lo dice; si el alta no entró, la lista queda como
  /// estaba. Devuelve el registro **guardado** —con el id que le puso la base— o
  /// `null` si falló, para que quien llama no anuncie un alta que no existe.
  Future<Apartado?> _escribir(Future<Apartado> Function() enviar) async {
    setState(() => _guardando = true);
    Apartado? guardado;
    Object? falla;
    try {
      guardado = await enviar();
    } on Exception catch (e) {
      falla = e;
    }
    await _cargar();
    if (!mounted) return null;
    setState(() => _guardando = false);
    if (guardado != null) return guardado;
    debugPrint('No se pudo guardar el apartado: $falla');
    _mostrarAviso(
      'No se pudo guardar. Revisá la conexión a internet e intentá de nuevo.',
    );
    return null;
  }

  void _mostrarAviso(String mensaje) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(mensaje), backgroundColor: AppColors.alert),
      );
  }

  List<Apartado> _calcularFiltrados() {
    final query = _searchController.text.trim().toLowerCase();
    return (_apartados ?? const <Apartado>[]).where((apartado) {
      final coincideCliente =
          query.isEmpty || apartado.cliente.toLowerCase().contains(query);

      final coincideEstado =
          _estadoSeleccionado == null || apartado.estado == _estadoSeleccionado;

      final coincideFecha =
          _rangoFechas == null ||
          (apartado.vencimiento.isAfter(
                _rangoFechas!.start.subtract(const Duration(days: 1)),
              ) &&
              apartado.vencimiento.isBefore(
                _rangoFechas!.end.add(const Duration(days: 1)),
              ));

      return coincideCliente &&
          coincideEstado &&
          coincideFecha &&
          // Los apartados con saldo cubierto viven en el historial, no en el
          // listado principal. Este filtro no se mudó a la base: `esCerrado` sale
          // de `saldo`, y `saldo` sale de sumar las dos tablas hijas, así que la
          // base no puede aplicarlo.
          !apartado.esCerrado;
    }).toList();
  }

  Future<void> _abrirDetalle(Apartado apartado) async {
    final resultado = await Navigator.push<Apartado>(
      context,
      MaterialPageRoute(
        builder: (context) => ApartadoDetalleScreen(apartado: apartado),
      ),
    );
    if (resultado == null) {
      return;
    }
    if (!context.mounted) {
      return;
    }
    await _escribir(() => widget.repositorio.actualizar(resultado));
  }

  Future<void> _abrirNuevo() async {
    final apartado = await Navigator.push<Apartado>(
      context,
      MaterialPageRoute(builder: (context) => const NuevoApartadoScreen()),
    );
    if (apartado == null || !mounted) {
      return;
    }
    // No se avisa "más dinero pagado que su costo" como en el módulo 1: el saldo
    // de un apartado es `max(0, total - totalAbonado)` y nunca es negativo, así
    // que el caso no existe.
    final guardado = await _escribir(() => widget.repositorio.crear(apartado));
    if (guardado == null || !mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('Apartado registrado para ${guardado.cliente}')),
      );
  }

  Future<void> _seleccionarRangoFechas() async {
    final rango = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      initialDateRange: _rangoFechas,
    );
    if (rango != null) {
      setState(() => _rangoFechas = rango);
    }
  }

  @override
  Widget build(BuildContext context) {
    _filtro.refiltrar();
    final apartados = _filtro.items;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Apartados'),
        actions: [
          IconButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) =>
                    HistorialApartadosScreen(repositorio: widget.repositorio),
              ),
            ),
            tooltip: 'Historial',
            icon: const Icon(Icons.history),
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: _construirBuscador(),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: const Text('Todos'),
                        selected: _estadoSeleccionado == null,
                        labelStyle: labelChip(
                          selected: _estadoSeleccionado == null,
                        ),
                        onSelected: (_) =>
                            setState(() => _estadoSeleccionado = null),
                      ),
                    ),
                    for (final estado in ApartadoEstado.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(estado.label),
                          selected: _estadoSeleccionado == estado,
                          labelStyle: labelChip(
                            selected: _estadoSeleccionado == estado,
                          ),
                          onSelected: (selected) {
                            setState(() {
                              _estadoSeleccionado = selected ? estado : null;
                            });
                          },
                        ),
                      ),
                    IconButton(
                      onPressed: _seleccionarRangoFechas,
                      tooltip: 'Filtrar por fechas',
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.date_range,
                        color: _rangoFechas == null
                            ? AppColors.text
                            : AppColors.secondary,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
              if (_rangoFechas != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _formatoRango(_rangoFechas!),
                          style: const TextStyle(color: AppColors.text),
                        ),
                      ),
                      InkWell(
                        onTap: () => setState(() => _rangoFechas = null),
                        borderRadius: BorderRadius.circular(12),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.close,
                            size: 18,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              Expanded(
                child: _error != null
                    ? LecturaFallida(
                        onReintentar: _cargar,
                        detalle: '$_error',
                        que: 'los apartados',
                      )
                    : _apartados == null
                    ? const Center(child: CircularProgressIndicator())
                    : apartados.isEmpty
                    ? const _EmptyState()
                    : _filtro.pintar(_construirLista),
              ),
            ],
          ),
          if (_guardando) const IndicadorGuardado(),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-apartados',
        // El velo vive en `body` y el FAB lo pinta el Scaffold **encima**, así
        // que el `AbsorbPointer` no lo frena: sin esto, guardar y tocar + al
        // mismo tiempo abriría un alta encima de la que ya está volando.
        onPressed: _guardando ? null : _abrirNuevo,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        tooltip: 'Agregar nuevo registro',
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _construirBuscador() {
    final hayTexto = _searchController.text.isNotEmpty;
    final cache = _buscador;
    if (cache != null && cache.hayTexto == hayTexto) {
      return cache.campo;
    }
    final campo = TextField(
      controller: _searchController,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: 'Buscar por cliente',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: hayTexto
            ? IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _searchController.clear();
                  setState(() {});
                },
              )
            : null,
        border: bordeBusqueda,
        enabledBorder: bordeBusqueda,
        focusedBorder: bordeBusquedaFoco,
      ),
    );
    _buscador = (hayTexto: hayTexto, campo: campo);
    return campo;
  }

  Widget _construirLista(List<Apartado> items) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      itemCount: items.length,
      itemBuilder: (context, index) => _ApartadoCard(
        apartado: items[index],
        onTap: _abrirDetalle,
      ),
    );
  }
}

String _formatoRango(DateTimeRange rango) {
  return '${formatearFecha(rango.start)} - ${formatearFecha(rango.end)}';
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

class _ApartadoCard extends StatelessWidget {
  const _ApartadoCard({required this.apartado, required this.onTap});

  final Apartado apartado;
  final ValueChanged<Apartado> onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onTap(apartado),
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
                      apartado.cliente,
                      style: const TextStyle(
                        color: AppColors.secondary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  _EstadoChip(estado: apartado.estado),
                ],
              ),
              if (apartado.resumenProductos.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  apartado.resumenProductos,
                  style: const TextStyle(color: AppColors.text),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                'Registrado por ${apartado.creadoPor}',
                style: const TextStyle(color: AppColors.text),
              ),
              const SizedBox(height: 4),
              Text(
                'Vencimiento: ${formatearFecha(apartado.vencimiento)}',
                style: const TextStyle(color: AppColors.text),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Total: ${formatearMonto(apartado.total)}',
                    style: const TextStyle(color: AppColors.text),
                  ),
                  Text(
                    'Saldo: ${formatearMonto(apartado.saldo)}',
                    style: const TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.w600,
                    ),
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
  const _EstadoChip({required this.estado});

  final ApartadoEstado estado;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: estado.color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        estado.label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}