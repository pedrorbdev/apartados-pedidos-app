import 'package:flutter/material.dart';

import '../data/mock_pedidos_productos.dart';
import '../models/pedido_producto.dart';
import '../theme/app_colors.dart';
import 'nuevo_pedido_producto_screen.dart';
import 'pedido_producto_detalle_screen.dart';

class PedidosProductosScreen extends StatefulWidget {
  const PedidosProductosScreen({super.key});

  @override
  State<PedidosProductosScreen> createState() => _PedidosProductosScreenState();
}

class _PedidosProductosScreenState extends State<PedidosProductosScreen> {
  String _query = '';
  EstadoPedido? _estado;
  DateTimeRange? _rango;

  List<PedidoProducto> get _filtrados {
    final q = _query.trim().toLowerCase();
    return mockPedidosProductos.where((p) {
      final coincideBusqueda = q.isEmpty ||
          p.cliente.toLowerCase().contains(q) ||
          p.producto.toLowerCase().contains(q);
      final coincideEstado = _estado == null || p.estado == _estado;
      final coincideRango = _rango == null ||
          (!p.fechaSolicitada.isBefore(_rango!.start) &&
              !p.fechaSolicitada.isAfter(_rango!.end));
      return !p.esCerrado &&
          coincideBusqueda &&
          coincideEstado &&
          coincideRango;
    }).toList();
  }

  Future<void> _abrirDetalle(PedidoProducto pedido, int indice) async {
    final resultado = await Navigator.push<PedidoProducto>(
      context,
      MaterialPageRoute(
        builder: (context) => PedidoProductoDetalleScreen(pedido: pedido),
      ),
    );
    if (resultado == null || indice < 0) {
      return;
    }
    if (!context.mounted) {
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
      setState(() => _rango = rango);
    }
  }

  @override
  Widget build(BuildContext context) {
    final registros = _filtrados;
    return Scaffold(
      appBar: AppBar(title: const Text('Pedidos de Productos')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: 'Buscar por cliente o producto',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _chipEstado(null, 'Todos'),
                        ...EstadoPedido.values.map(
                          (e) => _chipEstado(e, _nombreEstado(e)),
                        ),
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
          Expanded(
            child: registros.isEmpty
                ? const Center(
                    child: Text(
                      'Sin resultados',
                      style: TextStyle(color: AppColors.text),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: registros.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final pedido = registros[index];
                      final indice = mockPedidosProductos.indexOf(pedido);
                      return _PedidoCard(
                        pedido: pedido,
                        onTap: (p) => _abrirDetalle(p, indice),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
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
          setState(() => mockPedidosProductos.add(pedido));
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text('Pedido registrado para ${pedido.cliente}'),
              ),
            );
        },
        backgroundColor: AppColors.secondary,
        foregroundColor: Colors.white,
        tooltip: 'Agregar nuevo registro',
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _chipEstado(EstadoPedido? estado, String label) {
    final seleccionado = _estado == estado;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: seleccionado,
        onSelected: (_) => setState(() => _estado = estado),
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
                        color: AppColors.text,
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
                '${pedido.producto} · ${_formatoFecha(pedido.fechaSolicitada)}',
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
            ],
          ),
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
    final estado = pedido.esPendienteVencido
        ? EstadoPedido.retrasado
        : pedido.estado;
    final color = switch (estado) {
      EstadoPedido.pendiente => AppColors.secondary,
      EstadoPedido.retrasado => AppColors.alert,
      EstadoPedido.entregado => AppColors.primary,
      EstadoPedido.cancelado => AppColors.alert,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        _nombreEstado(estado),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

String _nombreEstado(EstadoPedido estado) {
  return switch (estado) {
    EstadoPedido.pendiente => 'Pendiente',
    EstadoPedido.retrasado => 'Retrasado',
    EstadoPedido.entregado => 'Entregado',
    EstadoPedido.cancelado => 'Cancelado',
  };
}

String _formatoFecha(DateTime fecha) {
  final d = fecha.day.toString().padLeft(2, '0');
  final m = fecha.month.toString().padLeft(2, '0');
  return '$d/$m/${fecha.year}';
}
