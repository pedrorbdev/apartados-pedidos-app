import 'package:flutter/material.dart';

import '../data/mock_apartados.dart';
import '../models/apartado.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/filtro_lista.dart';
import '../widgets/validacion_pedido.dart';
import 'apartado_detalle_screen.dart';
import 'historial_apartados_screen.dart';
import 'nuevo_apartado_screen.dart';

class ApartadosScreen extends StatefulWidget {
  const ApartadosScreen({super.key});

  @override
  State<ApartadosScreen> createState() => _ApartadosScreenState();
}

class _ApartadosScreenState extends State<ApartadosScreen> {
  final TextEditingController _searchController = TextEditingController();
  ApartadoEstado? _estadoSeleccionado;
  DateTimeRange? _rangoFechas;

  late final FiltroLista<Apartado> _filtro = FiltroLista(_calcularFiltrados);

  /// SPEC 17: el buscador solo cambia cuando el texto pasa de vacío a con texto
  /// o al revés —el botón de limpiar—, así que se guardan las dos versiones en
  /// vez de construirlo en cada tecla. El texto vive en [_searchController].
  ({bool hayTexto, Widget campo})? _buscador;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Apartado> _calcularFiltrados() {
    final query = _searchController.text.trim().toLowerCase();
    return mockApartados.where((apartado) {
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
          // Los liquidados viven en el historial, no en el listado principal.
          !apartado.esCerrado;
    }).toList();
  }

  Future<void> _abrirDetalle(Apartado apartado) async {
    final id = apartado.id;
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
    final indice = mockApartados.indexWhere((a) => a.id == id);
    if (indice < 0) {
      return;
    }
    setState(() => mockApartados[indice] = resultado);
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
                builder: (context) => const HistorialApartadosScreen(),
              ),
            ),
            tooltip: 'Historial',
            icon: const Icon(Icons.history),
          ),
        ],
      ),
      body: Column(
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
                    labelStyle: labelChip(selected: _estadoSeleccionado == null),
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
                      child: Icon(Icons.close, size: 18, color: AppColors.text),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Expanded(
            child: apartados.isEmpty
                ? const _EmptyState()
                : _filtro.pintar(_construirLista),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-apartados',
        onPressed: () async {
          final apartado = await Navigator.push<Apartado>(
            context,
            MaterialPageRoute(
              builder: (context) => const NuevoApartadoScreen(),
            ),
          );
          if (apartado == null || !context.mounted) {
            return;
          }
          setState(() => mockApartados.add(apartado));
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text('Apartado registrado para ${apartado.cliente}'),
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
