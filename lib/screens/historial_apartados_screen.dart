import 'package:flutter/material.dart';

import '../data/apartados_repository.dart';
import '../models/apartado.dart';
import '../models/historial.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/estado_supabase.dart';
import '../widgets/filtro_lista.dart';
import '../widgets/validacion_pedido.dart';
import 'apartado_historial_detalle_screen.dart';

/// Vista de solo lectura de los apartados con saldo cubierto. Es el espejo de
/// [ApartadosScreen] con la fuente invertida: en lugar de excluir los cerrados,
/// la pantalla los muestra. Al abrir purga los que llevan más de 21 días en el
/// historial.
///
/// No tiene chips de estado: no hay un estado único que justifique un filtro
/// de un solo valor y el estado ya se lee en el chip de cada card.
class HistorialApartadosScreen extends StatefulWidget {
  const HistorialApartadosScreen({
    super.key,
    this.repositorio = const ApartadosMockRepository(),
  });

  /// SPEC 19: la misma fuente que la lista principal. No hay filtro posible en
  /// la base —`esCerrado` sale de `saldo`, y `saldo` sale de sumar las dos tablas
  /// hijas—, así que el historial pide todos los apartados y filtra ella misma,
  /// porque también necesita el sello `fechaCierre` para purgar.
  final ApartadosRepository repositorio;

  @override
  State<HistorialApartadosScreen> createState() =>
      _HistorialApartadosScreenState();
}

class _HistorialApartadosScreenState extends State<HistorialApartadosScreen> {
  late final FiltroLista<Apartado> _filtro = FiltroLista(_calcularFiltrados);

  /// Cargados, o `null` mientras la fuente responde. La purga va dentro de
  /// [_cargar], así que el primer frame nunca muestra lo que ya tenía que caducar.
  List<Apartado>? _apartados;

  /// SPEC 19. Por qué no se pudo leer, o `null`. Sin esto la pantalla queda
  /// girando el indicador para siempre cuando la base no contesta.
  Object? _error;

  /// SPEC 17: el buscador no depende de nada que cambie, así que se construye
  /// una vez y escribir en él no lo reconstruye.
  Widget? _buscador;
  Widget? _rangoBoton;
  Widget? _rangoVisible;

  String _query = '';
  DateTimeRange? _rango;

  bool get _hayFiltros => _query.trim().isNotEmpty || _rango != null;

  void _quitarFiltros() {
    setState(() {
      _query = '';
      _rango = null;
    });
  }

  List<Apartado> _calcularFiltrados() {
    final q = _query.trim().toLowerCase();
    final registros = (_apartados ?? const <Apartado>[]).where((apartado) {
      final coincideBusqueda =
          q.isEmpty ||
          apartado.cliente.toLowerCase().contains(q) ||
          apartado.resumenProductos.toLowerCase().contains(q);
      // El rango lee la fecha de cierre, no la de vencimiento: el historial se
      // consulta por cuándo se liquidó el apartado. Un cierre nulo queda fuera.
      final cierre = apartado.fechaCierre;
      final coincideRango =
          _rango == null ||
          (cierre != null &&
              !DateUtils.dateOnly(cierre).isBefore(_rango!.start) &&
              !DateUtils.dateOnly(cierre).isAfter(_rango!.end));
      return apartado.esCerrado && coincideBusqueda && coincideRango;
    }).toList();
    registros.sort((a, b) {
      final cierreA = a.fechaCierre;
      final cierreB = b.fechaCierre;
      if (cierreA == null && cierreB == null) return 0;
      if (cierreA == null) return 1;
      if (cierreB == null) return -1;
      return cierreB.compareTo(cierreA);
    });
    return registros;
  }

  Future<void> _seleccionarRango() async {
    final rango = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      initialDateRange: _rango,
    );
    if (rango != null) {
      setState(
        () => _rango = DateTimeRange(
          start: DateUtils.dateOnly(rango.start),
          end: DateUtils.dateOnly(rango.end),
        ),
      );
    }
  }

  void _invalidarCabecera() {
    _rangoBoton = null;
    _rangoVisible = null;
  }

  Future<void> _abrirDetalle(Apartado apartado) async {
    // El historial no modifica registros, así que al volver no hay nada que
    // reemplazar en la lista: no se busca el id ni se hace setState.
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            ApartadoHistorialDetalleScreen(apartado: apartado),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  /// Purgar y leer van en la misma pasada: se piden todos los apartados, se
  /// reparten con [vencidoEnHistorial] —la misma regla de los otros dos
  /// historiales, y el mismo [historial.dart] sin tocar— y los que caducaron se
  /// borran uno por uno. Borrar y después leer sería una segunda ida a la base
  /// por lo mismo.
  ///
  /// La purga es la única escritura del módulo y no necesita velo propio: el
  /// indicador de [_apartados] la cubre entera, desde que se abre la pantalla
  /// hasta que la lista está. Lo que sí hace falta es no tragarse el error —si
  /// el read o algún `eliminar` falla, la pantalla ofrece reintentar en vez de
  /// quedarse girando—.
  Future<void> _cargar() async {
    try {
      final ahora = DateTime.now();
      final vencidos = <Apartado>[];
      final restantes = <Apartado>[];
      for (final apartado in await widget.repositorio.listar()) {
        if (vencidoEnHistorial(apartado.fechaCierre, ahora)) {
          vencidos.add(apartado);
        } else {
          restantes.add(apartado);
        }
      }
      for (final vencido in vencidos) {
        await widget.repositorio.eliminar(vencido.id);
      }
      if (!mounted) return;
      setState(() {
        _apartados = restantes;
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

  @override
  Widget build(BuildContext context) {
    _filtro.refiltrar();
    final registros = _filtro.items;
    return Scaffold(
      appBar: AppBar(title: const Text('Historial de apartados')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: _buscador ??= TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: 'Buscar por cliente o producto',
                prefixIcon: const Icon(Icons.search),
                border: bordeBusqueda,
                enabledBorder: bordeBusqueda,
                focusedBorder: bordeBusquedaFoco,
              ),
            ),
          ),
          _rangoBoton = _rangoBoton ?? _construirBotonRango(),
          if (_rango != null) _rangoVisible = _rangoVisible ?? _construirRangoVisible(),
          Expanded(
            child: _error != null
                ? LecturaFallida(
                    onReintentar: _cargar,
                    detalle: '$_error',
                    que: 'los apartados',
                  )
                : _apartados == null
                ? const Center(child: CircularProgressIndicator())
                : registros.isEmpty
                ? _ListaVacia(
                    hayFiltros: _hayFiltros,
                    onQuitarFiltros: _quitarFiltros,
                  )
                : _filtro.pintar(_construirLista),
          ),
        ],
      ),
    );
  }

  Widget _construirBotonRango() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          IconButton(
            onPressed: _seleccionarRango,
            tooltip: 'Filtrar por fechas',
            padding: EdgeInsets.zero,
            icon: Icon(
              Icons.date_range,
              color: _rango == null ? AppColors.text : AppColors.secondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirRangoVisible() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${formatearFecha(_rango!.start)} — ${formatearFecha(_rango!.end)}',
              style: const TextStyle(color: AppColors.text),
            ),
          ),
          InkWell(
            onTap: () => setState(() {
              _rango = null;
              _invalidarCabecera();
            }),
            borderRadius: BorderRadius.circular(12),
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.close, size: 18, color: AppColors.text),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirLista(List<Apartado> items) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) => _ApartadoCard(
        apartado: items[index],
        onTap: _abrirDetalle,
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
    final cierre = apartado.fechaCierre;
    return InkWell(
      onTap: () => onTap(apartado),
      borderRadius: BorderRadius.circular(12),
      child: Card(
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
                      apartado.cliente,
                      style: const TextStyle(
                        color: AppColors.secondary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  _EstadoChip(
                    texto: apartado.etiquetaHistorial,
                    color: apartado.colorHistorial,
                  ),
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
              const SizedBox(height: 4),
              Text(
                cierre == null
                    ? 'Sin fecha de cierre'
                    : 'Cerrado el ${formatearFecha(cierre)}',
                style: TextStyle(color: AppColors.text.withValues(alpha: 0.7)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ListaVacia extends StatelessWidget {
  const _ListaVacia({required this.hayFiltros, required this.onQuitarFiltros});

  final bool hayFiltros;
  final VoidCallback onQuitarFiltros;

  @override
  Widget build(BuildContext context) {
    final titulo = hayFiltros
        ? 'Ningún apartado coincide con los filtros'
        : 'Todavía no hay apartados en el historial';
    final mensaje = hayFiltros
        ? 'Prueba con otro cliente o producto.'
        : 'Usa este espacio para revisar los apartados con el saldo cubierto';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              hayFiltros ? Icons.search_off : Icons.inbox_outlined,
              size: 48,
              color: AppColors.text,
            ),
            const SizedBox(height: 12),
            Text(
              titulo,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              mensaje,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.text),
            ),
            if (hayFiltros) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onQuitarFiltros,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary),
                ),
                icon: const Icon(Icons.filter_alt_off_outlined),
                label: const Text('Quitar filtros'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EstadoChip extends StatelessWidget {
  const _EstadoChip({required this.texto, required this.color});

  final String texto;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        texto,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
