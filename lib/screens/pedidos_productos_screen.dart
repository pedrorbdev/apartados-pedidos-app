import 'package:flutter/material.dart';

import '../data/mock_pedidos_productos.dart';
import '../models/pedido_producto.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/filtro_lista.dart';
import '../widgets/validacion_pedido.dart';
import 'historial_pedidos_screen.dart';
import 'nuevo_pedido_producto_screen.dart';
import 'pedido_producto_detalle_screen.dart';

class PedidosProductosScreen extends StatefulWidget {
  const PedidosProductosScreen({super.key});

  @override
  State<PedidosProductosScreen> createState() => _PedidosProductosScreenState();
}

class _PedidosProductosScreenState extends State<PedidosProductosScreen> {
  late final FiltroLista<PedidoProducto> _filtro = FiltroLista(_calcularFiltrados);

  /// SPEC 17: el buscador no depende de nada que cambie, así que se construye
  /// una vez y se devuelve siempre la misma instancia. `updateChild` ve el mismo
  /// widget y no baja a reconstruir el `TextField`.
  Widget? _buscador;

  /// Lo mismo con la fila de chips y la del rango: dependen de `_estado` y
  /// `_rango`, no del texto, así que escribir en el buscador las deja intactas.
  /// Se invalidan al cambiar un chip o el rango, no al teclear.
  Widget? _chips;
  Widget? _rangoVisible;

  String _query = '';
  EstadoPedido? _estado;
  DateTimeRange? _rango;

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

  List<PedidoProducto> _calcularFiltrados() {
    final q = _query.trim().toLowerCase();
    return mockPedidosProductos.where((p) {
      final coincideBusqueda =
          q.isEmpty ||
          p.cliente.toLowerCase().contains(q) ||
          p.producto.toLowerCase().contains(q);
      final coincideEstado = _estado == null || p.estadoEfectivo == _estado;
      final fecha = DateUtils.dateOnly(p.fechaSolicitada);
      final coincideRango =
          _rango == null ||
          (!fecha.isBefore(_rango!.start) && !fecha.isAfter(_rango!.end));
      return !p.esCerrado &&
          coincideBusqueda &&
          coincideEstado &&
          coincideRango;
    }).toList();
  }

  void _invalidarCabecera() {
    _chips = null;
    _rangoVisible = null;
  }

  void _seleccionarEstado(EstadoPedido? estado) {
    setState(() {
      _estado = estado;
      _invalidarCabecera();
    });
  }

  Future<void> _abrirDetalle(PedidoProducto pedido) async {
    final id = pedido.id;
    final resultado = await Navigator.push<PedidoProducto>(
      context,
      MaterialPageRoute(
        builder: (context) => PedidoProductoDetalleScreen(pedido: pedido),
      ),
    );
    if (resultado == null) {
      return;
    }
    if (!context.mounted) {
      return;
    }
    final indice = mockPedidosProductos.indexWhere((p) => p.id == id);
    if (indice < 0) {
      return;
    }
    setState(() => mockPedidosProductos[indice] = resultado);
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
  Widget build(BuildContext context) {
    _filtro.refiltrar();
    final registros = _filtro.items;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pedidos de Productos'),
        actions: [
          IconButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const HistorialPedidosScreen(),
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
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-productos',
        onPressed: () async {
          final pedido = await Navigator.push<PedidoProducto>(
            context,
            MaterialPageRoute(
              builder: (context) => const NuevoPedidoProductoScreen(),
            ),
          );
          if (pedido == null) {
            return;
          }
          if (!context.mounted) {
            return;
          }
          if (pedido.saldoNegativo) {
            _mostrarAviso(
              'El pedido se guardó con más dinero pagado que su costo, '
              'revísalo en el detalle',
            );
          }
          setState(() => mockPedidosProductos.add(pedido));
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text('Pedido registrado para ${pedido.cliente}'),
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
                  ...EstadoPedido.values.map((e) => _chipEstado(e, e.label)),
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
              '${formatearFecha(_rango!.start)} — '
              '${formatearFecha(_rango!.end)}',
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

  Widget _construirLista(List<PedidoProducto> items) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        return _PedidoCard(pedido: items[index], onTap: _abrirDetalle);
      },
    );
  }

  void _mostrarAviso(String mensaje) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(mensaje), backgroundColor: AppColors.alert),
      );
  }

  Widget _chipEstado(EstadoPedido? estado, String label) {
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

class _PedidoCard extends StatelessWidget {
  const _PedidoCard({required this.pedido, required this.onTap});

  final PedidoProducto pedido;
  final ValueChanged<PedidoProducto> onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onTap(pedido),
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
                      pedido.cliente,
                      style: const TextStyle(
                        color: AppColors.secondary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  _EstadoBadge(pedido: pedido),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${pedido.producto} · ${formatearFecha(pedido.fechaSolicitada)}',
                style: const TextStyle(color: AppColors.text),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    Icons.person_outline,
                    size: 16,
                    color: AppColors.text,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Registrado por: ${pedido.usuarioCreador}',
                    style: const TextStyle(color: AppColors.text),
                  ),
                ],
              ),
              if (pedido.costo != null) ...[
                const SizedBox(height: 8),
                _SaldoChip(pedido: pedido),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SaldoChip extends StatelessWidget {
  const _SaldoChip({required this.pedido});

  final PedidoProducto pedido;

  @override
  Widget build(BuildContext context) {
    final saldo = pedido.saldo ?? 0;
    final (color, texto) = switch (saldo) {
      final valor when valor < 0 => (
        AppColors.alert,
        'Saldo a favor: ${formatearMonto(valor.abs())}',
      ),
      0 => (AppColors.primary, 'Pagado por completo'),
      final valor => (
        AppColors.primary,
        'Saldo pendiente: ${formatearMonto(valor)}',
      ),
    };
    return Row(
      children: [
        Icon(Icons.account_balance_wallet_outlined, size: 16, color: color),
        const SizedBox(width: 4),
        Text(
          texto,
          style: TextStyle(color: color, fontWeight: FontWeight.w600),
        ),
      ],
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
        ? 'Ningún pedido coincide con los filtros'
        : 'Todavía no hay pedidos registrados';
    final mensaje = hayFiltros
        ? 'Prueba con otro cliente, producto o estado.'
        : 'Usa el botón + para registrar el primer pedido.';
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
  const _EstadoBadge({required this.pedido});

  final PedidoProducto pedido;

  @override
  Widget build(BuildContext context) {
    final estado = pedido.estadoEfectivo;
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
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
