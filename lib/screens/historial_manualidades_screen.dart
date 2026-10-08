import 'package:flutter/material.dart';

import '../data/manualidades_repository.dart';
import '../models/historial.dart';
import '../models/manualidad.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/estado_supabase.dart';
import '../widgets/filtro_lista.dart';
import '../widgets/validacion_pedido.dart';
import 'manualidad_historial_detalle_screen.dart';

/// Vista de solo lectura de los trabajos cerrados. Es el espejo de
/// [ManualidadesScreen] con la fuente invertida: en lugar de excluir los
/// cerrados, la pantalla los muestra. Al abrir purga los que llevan más de 21
/// días en el historial.
class HistorialManualidadesScreen extends StatefulWidget {
  const HistorialManualidadesScreen({
    super.key,
    this.repositorio = const ManualidadesMockRepository(),
  });

  final ManualidadesRepository repositorio;

  @override
  State<HistorialManualidadesScreen> createState() =>
      _HistorialManualidadesScreenState();
}

class _HistorialManualidadesScreenState
    extends State<HistorialManualidadesScreen> {
  late final FiltroLista<Manualidad> _filtro = FiltroLista(_calcularFiltrados);

  /// SPEC 17: el buscador no depende de nada que cambie, así que se construye
  /// una vez y escribir en él no lo reconstruye. La fila de chips y la del rango
  /// dependen de `_estado` y `_rango`, no del texto, y se invalidan al cambiar
  /// uno de los dos, no al teclear.
  Widget? _buscador;
  Widget? _chips;
  Widget? _rangoVisible;

  String _query = '';
  EstadoManualidad? _estado;
  DateTimeRange? _rango;

  List<Manualidad>? _manualidades;
  Object? _error;

  bool get _hayFiltros =>
      _query.trim().isNotEmpty || _estado != null || _rango != null;

  void _quitarFiltros() {
    setState(() {
      _query = '';
      _estado = null;
      _rango = null;
      _invalidarCabecera();
    });
  }

  void _invalidarCabecera() {
    _chips = null;
    _rangoVisible = null;
  }

  void _seleccionarEstado(EstadoManualidad? estado) {
    setState(() {
      _estado = estado;
      _invalidarCabecera();
    });
  }

  List<Manualidad> _calcularFiltrados() {
    final base = _manualidades ?? const <Manualidad>[];
    final q = _query.trim().toLowerCase();
    final registros = base.where((m) {
      final coincideBusqueda =
          q.isEmpty ||
          m.cliente.toLowerCase().contains(q) ||
          m.producto.toLowerCase().contains(q);
      final coincideEstado = _estado == null || m.estadoEfectivo == _estado;
      final cierre = m.fechaCierre;
      // El rango lee la fecha de cierre, no la de entrega: el historial se
      // consulta por cuándo se cerró el trabajo. Un cierre nulo queda fuera.
      final coincideRango =
          _rango == null ||
          (cierre != null &&
              !DateUtils.dateOnly(cierre).isBefore(_rango!.start) &&
              !DateUtils.dateOnly(cierre).isAfter(_rango!.end));
      return m.esCerrado && coincideBusqueda && coincideEstado && coincideRango;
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

  Future<void> _abrirDetalle(Manualidad manualidad) async {
    // El historial no modifica registros, así que al volver no hay nada que
    // reemplazar en la lista: no se busca el id ni se hace setState.
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            ManualidadHistorialDetalleScreen(manualidad: manualidad),
      ),
    );
  }

  Future<void> _seleccionarRango() async {
    final rango = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      initialDateRange: _rango,
    );
    if (rango != null) {
      setState(() {
        _rango = DateTimeRange(
          start: DateUtils.dateOnly(rango.start),
          end: DateUtils.dateOnly(rango.end),
        );
        _invalidarCabecera();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _manualidades = null;
      _error = null;
    });
    try {
      final datos = await widget.repositorio.listar();
      final datosAntes = List<Manualidad>.from(datos);
      depurarHistorial<Manualidad>(
        datos,
        (m) => m.fechaCierre,
        ahora: DateTime.now(),
      );
      for (final m in datosAntes) {
        if (!datos.contains(m)) {
          try {
            await widget.repositorio.eliminar(m.id);
          } catch (_) {
            // Ignoramos fallos de purga para no bloquear la carga
          }
        }
      }
      if (!mounted) {
        return;
      }
      setState(() => _manualidades = datos.where((m) => m.esCerrado).toList());
    } catch (e, st) {
      debugPrint('Error al cargar historial de manualidades: $e\n$st');
      if (!mounted) {
        return;
      }
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    _filtro.refiltrar();
    final registros = _filtro.items;
    return Scaffold(
      appBar: AppBar(title: const Text('Historial de manualidades')),
      body: Stack(
        children: [
          Column(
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
              _chips ??= _construirChips(),
              if (_rango != null) _rangoVisible ??= _construirRangoVisible(),
              Expanded(
                child: registros.isEmpty
                    ? _ListaVacia(
                        hayFiltros: _hayFiltros,
                        onQuitarFiltros: _quitarFiltros,
                      )
                    : _filtro.pintar(_construirLista),
              ),
            ],
          ),
          if (_manualidades == null && _error != null)
            LecturaFallida(
              que: 'los trabajos',
              onReintentar: _cargar,
            ),
        ],
      ),
    );
  }

  Widget _construirChips() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _chipEstado(null, 'Todos'),
                  _chipEstado(EstadoManualidad.entregado, 'Entregado'),
                  _chipEstado(EstadoManualidad.cancelado, 'Cancelado'),
                  IconButton(
                    onPressed: _seleccionarRango,
                    tooltip: 'Filtrar por fechas',
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.date_range,
                      color: _rango == null
                          ? AppColors.text
                          : AppColors.secondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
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

  Widget _construirLista(List<Manualidad> items) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) => _ManualidadCard(
        manualidad: items[index],
        onTap: _abrirDetalle,
      ),
    );
  }

  Widget _chipEstado(EstadoManualidad? estado, String label) {
    final seleccionado = _estado == estado;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: seleccionado,
        onSelected: (_) => _seleccionarEstado(estado),
      ),
    );
  }
}

class _ManualidadCard extends StatelessWidget {
  const _ManualidadCard({required this.manualidad, required this.onTap});

  final Manualidad manualidad;
  final ValueChanged<Manualidad> onTap;

  @override
  Widget build(BuildContext context) {
    final cierre = manualidad.fechaCierre;
    return InkWell(
      onTap: () => onTap(manualidad),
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
                children: [
                  Expanded(
                    child: Text(
                      manualidad.cliente,
                      style: const TextStyle(
                        color: AppColors.secondary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  _EstadoBadge(estado: manualidad.estadoEfectivo),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                manualidad.producto,
                style: const TextStyle(color: AppColors.text),
              ),
              const SizedBox(height: 8),
              Text(
                'Entrega: ${formatearFecha(manualidad.fechaEntrega)}',
                style: const TextStyle(color: AppColors.text),
              ),
              const SizedBox(height: 4),
              Text(
                'Registrado por: ${manualidad.creadoPor}',
                style: const TextStyle(color: AppColors.text),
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
        ? 'Ningún trabajo coincide con los filtros'
        : 'Todavía no hay trabajos en el historial';
    final mensaje = hayFiltros
        ? 'Prueba con otro cliente, producto o estado.'
        : 'Usa este espacio para revisar los trabajos cerrados';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              hayFiltros ? Icons.search_off : Icons.inbox_outlined,
              size: 48,
              color: AppColors.text.withValues(alpha: 0.5),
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

class _EstadoBadge extends StatelessWidget {
  const _EstadoBadge({required this.estado});

  final EstadoManualidad estado;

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
        style: const TextStyle(color: Colors.white, fontSize: 12),
      ),
    );
  }
}
