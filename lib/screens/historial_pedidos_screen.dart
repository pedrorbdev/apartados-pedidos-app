import 'package:flutter/material.dart';

import '../data/pedidos_productos_repository.dart';
import '../models/historial.dart';
import '../models/pedido_producto.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/estado_supabase.dart';
import '../widgets/filtro_lista.dart';
import '../widgets/validacion_pedido.dart';
import 'pedido_producto_historial_detalle_screen.dart';

/// Vista de solo lectura de los pedidos cerrados. Es el espejo de
/// [PedidosProductosScreen] con la fuente invertida: en lugar de excluir los
/// cerrados, la pantalla los muestra. Al abrir purga los que llevan más de 21
/// días en el historial.
class HistorialPedidosScreen extends StatefulWidget {
  const HistorialPedidosScreen({
    super.key,
    this.repositorio = const PedidosProductosMockRepository(),
  });

  /// SPEC 18: la misma fuente que la lista principal. El historial pide todos
  /// los pedidos y filtra ella misma, porque también necesita el sello
  /// `fechaCierre` para purgar.
  final PedidosProductosRepository repositorio;

  @override
  State<HistorialPedidosScreen> createState() => _HistorialPedidosScreenState();
}

class _HistorialPedidosScreenState extends State<HistorialPedidosScreen> {
  late final FiltroLista<PedidoProducto> _filtro = FiltroLista(
    _calcularFiltrados,
  );

  /// Cargados, o `null` mientras la fuente responde. La purga del `initState`
  /// va antes de la carga, así que el primer frame nunca muestra lo que ya
  /// tenía que caducar.
  List<PedidoProducto>? _pedidos;

  /// SPEC 18. Por qué no se pudo leer, o `null`. Sin esto la pantalla queda
  /// girando el indicador para siempre cuando la base no contesta.
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  /// Purgar y leer van en la misma pasada: se piden todos los pedidos, se
  /// reparte con [vencidoEnHistorial] —la misma regla de los otros dos
  /// historiales, y el mismo [historial.dart] sin tocar— y los que caducaron se
  /// borran uno por uno. Borrar y después leer sería una segunda ida a la base
  /// por lo mismo.
  ///
  /// La purga es la única escritura del módulo y no necesita velo propio: el
  /// indicador de [_pedidos] la cubre entera, desde que se abre la pantalla
  /// hasta que la lista está. Lo que sí hace falta es no tragarse el error —si
  /// el read o algún delete falla, la pantalla ofrece reintentar en vez de
  /// quedarse girando—.
  Future<void> _cargar() async {
    try {
      final ahora = DateTime.now();
      final vencidos = <PedidoProducto>[];
      final restantes = <PedidoProducto>[];
      for (final pedido in await widget.repositorio.listar(
        incluirCerrados: true,
      )) {
        if (vencidoEnHistorial(pedido.fechaCierre, ahora)) {
          vencidos.add(pedido);
        } else {
          restantes.add(pedido);
        }
      }
      for (final vencido in vencidos) {
        await widget.repositorio.eliminar(vencido.id);
      }
      if (!mounted) return;
      setState(() {
        _pedidos = restantes;
        _error = null;
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _pedidos = null;
        _error = e;
      });
    }
  }

  /// SPEC 17: el buscador no depende de nada que cambie, así que se construye
  /// una vez y escribir en él no lo reconstruye. La fila de chips y la del rango
  /// dependen de `_estado` y `_rango`, no del texto, y se invalidan al cambiar
  /// uno de los dos, no al teclear.
  Widget? _buscador;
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

  List<PedidoProducto> _calcularFiltrados() {
    final q = _query.trim().toLowerCase();
    final registros = (_pedidos ?? const <PedidoProducto>[]).where((p) {
      final coincideBusqueda =
          q.isEmpty ||
          p.cliente.toLowerCase().contains(q) ||
          p.producto.toLowerCase().contains(q);
      final coincideEstado = _estado == null || p.estadoEfectivo == _estado;
      final cierre = p.fechaCierre;
      final coincideRango =
          _rango == null ||
          (cierre != null &&
              !DateUtils.dateOnly(cierre).isBefore(_rango!.start) &&
              !DateUtils.dateOnly(cierre).isAfter(_rango!.end));
      return p.esCerrado && coincideBusqueda && coincideEstado && coincideRango;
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

  Future<void> _abrirDetalle(PedidoProducto pedido) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            PedidoProductoHistorialDetalleScreen(pedido: pedido),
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
  Widget build(BuildContext context) {
    _filtro.refiltrar();
    final registros = _filtro.items;
    return Scaffold(
      appBar: AppBar(title: const Text('Historial de pedidos')),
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
            child: _error != null
                ? LecturaFallida(onReintentar: _cargar, detalle: '$_error')
                : _pedidos == null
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
                  _chipEstado(EstadoPedido.entregado, 'Entregado'),
                  _chipEstado(EstadoPedido.cancelado, 'Cancelado'),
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

  Widget _construirLista(List<PedidoProducto> items) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) =>
          _PedidoCard(pedido: items[index], onTap: _abrirDetalle),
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
    final cierre = pedido.fechaCierre;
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
                '${pedido.producto} · '
                '${formatearFecha(pedido.fechaSolicitada)}',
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
              const SizedBox(height: 4),
              Text(
                cierre == null
                    ? 'Sin fecha de cierre'
                    : 'Cerrado el ${formatearFecha(cierre)}',
                style: TextStyle(color: AppColors.text.withValues(alpha: 0.7)),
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
        : 'Todavía no hay pedidos en el historial';
    final mensaje = hayFiltros
        ? 'Prueba con otro cliente, producto o estado.'
        : 'Usa este espacio para revisar los pedidos cerrados';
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
