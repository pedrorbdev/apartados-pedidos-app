import 'package:flutter/material.dart';

import '../data/mock_manualidades.dart';
import '../models/manualidad.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/filtro_lista.dart';
import 'historial_manualidades_screen.dart';
import 'manualidad_detalle_screen.dart';
import 'nuevo_pedido_manualidad_screen.dart';

class ManualidadesScreen extends StatefulWidget {
  const ManualidadesScreen({super.key});

  @override
  State<ManualidadesScreen> createState() => _ManualidadesScreenState();
}

class _ManualidadesScreenState extends State<ManualidadesScreen> {
  late final FiltroLista<Manualidad> _filtro = FiltroLista(_calcularFiltradas);

  /// SPEC 17: el buscador no depende de nada que cambie, así que se construye
  /// una vez y escribir en él no lo reconstruye.
  Widget? _buscador;

  String _busqueda = '';
  EstadoManualidad? _filtroEstado;
  DateTimeRange? _rango;

  List<Manualidad> _calcularFiltradas() {
    return mockManualidades.where((m) {
      final coincideBusqueda =
          _busqueda.isEmpty ||
          m.cliente.toLowerCase().contains(_busqueda.toLowerCase());
      final coincideEstado =
          _filtroEstado == null || m.estadoEfectivo == _filtroEstado;
      final coincideRango =
          _rango == null ||
          (!m.fechaEntrega.isBefore(_rango!.start) &&
              !m.fechaEntrega.isAfter(_rango!.end));
      // Los cerrados viven en el historial:listarlos aquí los duplicaría.
      // Los chips de Entregado y Cancelado se quedan y devuelven vacío, igual
      // que en el listado de pedidos.
      return !m.esCerrado &&
          coincideBusqueda &&
          coincideEstado &&
          coincideRango;
    }).toList();
  }

  Future<void> _abrirDetalle(Manualidad manualidad) async {
    final id = manualidad.id;
    final resultado = await Navigator.push<Manualidad>(
      context,
      MaterialPageRoute(
        builder: (context) => ManualidadDetalleScreen(manualidad: manualidad),
      ),
    );
    if (resultado == null) {
      return;
    }
    if (!context.mounted) {
      return;
    }
    final indice = mockManualidades.indexWhere((m) => m.id == id);
    if (indice < 0) {
      return;
    }
    setState(() => mockManualidades[indice] = resultado);
    _filtro.invalidar();
  }

  Future<void> _abrirHistorial() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const HistorialManualidadesScreen(),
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
      setState(() => _rango = rango);
    }
  }

  @override
  Widget build(BuildContext context) {
    _filtro.refiltrar();
    final registros = _filtro.items;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pedidos de Manualidades'),
        actions: [
          IconButton(
            onPressed: _abrirHistorial,
            icon: const Icon(Icons.history),
            tooltip: 'Historial',
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: _buscador ??= TextField(
              onChanged: (value) => setState(() => _busqueda = value),
              decoration: InputDecoration(
                hintText: 'Buscar por cliente',
                prefixIcon: Icon(Icons.search),
                border: bordeBusqueda,
                enabledBorder: bordeBusqueda,
                focusedBorder: bordeBusquedaFoco,
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _chip(null),
                for (final estado in EstadoManualidad.values) _chip(estado),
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
          if (_rango != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_formatoFecha(_rango!.start)} — '
                      '${_formatoFecha(_rango!.end)}',
                      style: const TextStyle(color: AppColors.text),
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _rango = null),
                    borderRadius: BorderRadius.circular(12),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(Icons.close, size: 18, color: AppColors.text),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: registros.isEmpty
                ? const Center(child: Text('Sin resultados'))
                : _filtro.pintar(_construirLista),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-manualidades',
        onPressed: () async {
          final manualidad = await Navigator.push<Manualidad>(
            context,
            MaterialPageRoute(
              builder: (context) => const NuevoPedidoManualidadScreen(),
            ),
          );
          if (manualidad == null || !context.mounted) {
            return;
          }
          setState(() => mockManualidades.add(manualidad));
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text('Pedido registrado para ${manualidad.cliente}'),
              ),
            );
        },
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        tooltip: 'Agregar nuevo registro',
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _construirLista(List<Manualidad> items) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      itemCount: items.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) => _ManualidadCard(
        manualidad: items[index],
        onTap: _abrirDetalle,
      ),
    );
  }

  Widget _chip(EstadoManualidad? estado) {
    final label = estado?.label ?? 'Todos';
    final selected = _filtroEstado == estado;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _filtroEstado = estado),
        labelStyle: labelChip(selected: selected),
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
    final fecha = manualidad.fechaEntrega;
    final fechaText =
        '${fecha.day.toString().padLeft(2, '0')}/'
        '${fecha.month.toString().padLeft(2, '0')}/'
        '${fecha.year}';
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
                'Entrega: $fechaText',
                style: const TextStyle(color: AppColors.text),
              ),
              const SizedBox(height: 4),
              Text(
                'Registrado por: ${manualidad.creadoPor}',
                style: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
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

String _formatoFecha(DateTime fecha) {
  final d = fecha.day.toString().padLeft(2, '0');
  final m = fecha.month.toString().padLeft(2, '0');
  return '$d/$m/${fecha.year}';
}
