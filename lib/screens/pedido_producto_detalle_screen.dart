import 'package:flutter/material.dart';

import '../models/pedido_producto.dart';
import '../theme/app_colors.dart';

class PedidoProductoDetalleScreen extends StatefulWidget {
  const PedidoProductoDetalleScreen({super.key, required this.pedido});

  final PedidoProducto pedido;

  @override
  State<PedidoProductoDetalleScreen> createState() =>
      _PedidoProductoDetalleScreenState();
}

class _PedidoProductoDetalleScreenState
    extends State<PedidoProductoDetalleScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _clienteController;
  late final TextEditingController _telefonoController;
  late final TextEditingController _productoController;
  late final TextEditingController _costoController;
  late final TextEditingController _anticipoController;
  late final TextEditingController _notaController;
  late final TextEditingController _fechaController;
  late PedidoProducto _pedido;
  late DateTime _fechaSolicitada;

  @override
  void initState() {
    super.initState();
    _pedido = widget.pedido.esPendienteVencido
        ? widget.pedido.copyWith(estado: EstadoPedido.retrasado)
        : widget.pedido;
    _fechaSolicitada = _pedido.fechaSolicitada;
    _clienteController = TextEditingController(text: _pedido.cliente);
    _telefonoController = TextEditingController(text: _pedido.telefono ?? '');
    _productoController = TextEditingController(text: _pedido.producto);
    _costoController = TextEditingController(
      text: _pedido.costo == null ? '' : _pedido.costo!.toStringAsFixed(2),
    );
    _anticipoController = TextEditingController(
      text: _pedido.anticipo == null ? '' : _pedido.anticipo!.toStringAsFixed(2),
    );
    _notaController = TextEditingController(text: _pedido.nota ?? '');
    _fechaController = TextEditingController(
      text: _formatoFecha(_fechaSolicitada),
    );
  }

  @override
  void dispose() {
    _clienteController.dispose();
    _telefonoController.dispose();
    _productoController.dispose();
    _costoController.dispose();
    _anticipoController.dispose();
    _notaController.dispose();
    _fechaController.dispose();
    super.dispose();
  }

  Future<void> _seleccionarFecha() async {
    final fecha = await showDatePicker(
      context: context,
      initialDate: _fechaSolicitada,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (fecha != null) {
      setState(() {
        _fechaSolicitada = fecha;
        _fechaController.text = _formatoFecha(fecha);
      });
    }
  }

  String? _validarObligatorio(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Este campo es obligatorio';
    }
    return null;
  }

  String? _validarMontoOpcional(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }
    final monto = double.tryParse(value);
    if (monto == null) {
      return 'Ingresa un número válido';
    }
    if (monto < 0) {
      return 'Debe ser mayor o igual a 0';
    }
    return null;
  }

  String? _validarCosto(String? value) {
    final errorMonto = _validarMontoOpcional(value);
    if (errorMonto != null) {
      return errorMonto;
    }
    if (value != null && value.trim().isNotEmpty) {
      final costo = double.tryParse(value);
      final anticipo = double.tryParse(_anticipoController.text);
      if (costo != null && anticipo != null && costo < anticipo) {
        return 'El costo no puede ser menor a lo ya pagado '
            '(${anticipo.toStringAsFixed(2)})';
      }
    }
    return null;
  }

  Future<void> _confirmarCambioEstado(EstadoPedido nuevoEstado) async {
    final esEntrega = nuevoEstado == EstadoPedido.entregado;
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          esEntrega ? 'Marcar como entregado' : 'Marcar como cancelado',
        ),
        content: Text(
          esEntrega
              ? '¿Confirmas que el pedido de ${_pedido.cliente} ya fue entregado?'
              : '¿Confirmas que el pedido de ${_pedido.cliente} fue cancelado?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: esEntrega ? AppColors.primary : AppColors.alert,
              foregroundColor: Colors.white,
            ),
            child: Text(esEntrega ? 'Sí, entregado' : 'Sí, cancelar'),
          ),
        ],
      ),
    );
    if (confirmado != true || !mounted) {
      return;
    }
    setState(() => _pedido = _pedido.copyWith(estado: nuevoEstado));
  }

  void _guardar() {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final nota = _notaController.text.trim();
    Navigator.pop(
      context,
      _pedido.copyWith(
        cliente: _clienteController.text.trim(),
        telefono: _telefonoController.text.trim(),
        producto: _productoController.text.trim(),
        fechaSolicitada: _fechaSolicitada,
        costo: double.tryParse(_costoController.text.trim()),
        anticipo: double.tryParse(_anticipoController.text.trim()),
        nota: nota.isEmpty ? null : nota,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalle del pedido'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(child: _EstadoBadge(estado: _pedido.estado)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                elevation: 0,
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _pedido.cliente,
                        style: const TextStyle(
                          color: AppColors.text,
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _pedido.producto,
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
                            'Registrado por: ${_pedido.usuarioCreador}',
                            style: const TextStyle(color: AppColors.text),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _clienteController,
                validator: _validarObligatorio,
                textCapitalization: TextCapitalization.words,
                decoration: _decoration('Cliente', Icons.person_outline),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _telefonoController,
                validator: _validarObligatorio,
                keyboardType: TextInputType.phone,
                decoration: _decoration('Teléfono', Icons.phone_outlined),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _productoController,
                validator: _validarObligatorio,
                textCapitalization: TextCapitalization.sentences,
                decoration: _decoration('Producto', Icons.shopping_bag_outlined),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _fechaController,
                readOnly: true,
                onTap: _seleccionarFecha,
                decoration: _decoration(
                  'Fecha solicitada',
                  Icons.calendar_today_outlined,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _costoController,
                validator: _validarCosto,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: _decoration('Costo (opcional)', Icons.attach_money),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _anticipoController,
                validator: _validarMontoOpcional,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: _decoration(
                  'Anticipo (opcional)',
                  Icons.payments_outlined,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _notaController,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 3,
                decoration: _decoration('Nota (opcional)', Icons.notes_outlined),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _guardar,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                icon: const Icon(Icons.save_outlined),
                label: const Text('Guardar cambios'),
              ),
              if (!_pedido.esCerrado) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => _confirmarCambioEstado(
                    EstadoPedido.entregado,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: const BorderSide(color: AppColors.primary),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Marcar como entregado'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => _confirmarCambioEstado(
                    EstadoPedido.cancelado,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.alert,
                    side: const BorderSide(color: AppColors.alert),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('Marcar como cancelado'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _decoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: AppColors.primary),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }
}

class _EstadoBadge extends StatelessWidget {
  const _EstadoBadge({required this.estado});

  final EstadoPedido estado;

  @override
  Widget build(BuildContext context) {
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
