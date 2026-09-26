import 'package:flutter/material.dart';

import '../data/mock_pedidos_productos.dart';
import '../models/pedido_producto.dart';
import '../theme/app_colors.dart';

const String usuarioDemo = 'Susy Torres';

class NuevoPedidoProductoScreen extends StatefulWidget {
  const NuevoPedidoProductoScreen({super.key});

  @override
  State<NuevoPedidoProductoScreen> createState() =>
      _NuevoPedidoProductoScreenState();
}

class _NuevoPedidoProductoScreenState extends State<NuevoPedidoProductoScreen> {
  final _formKey = GlobalKey<FormState>();
  final _clienteController = TextEditingController();
  final _telefonoController = TextEditingController();
  final _productoController = TextEditingController();
  final _costoController = TextEditingController();
  final _anticipoController = TextEditingController();
  final _notaController = TextEditingController();
  final _fechaController = TextEditingController(
    text: _formatoFecha(DateTime.now()),
  );
  DateTime _fechaSolicitada = DateTime.now();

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

  String? _validarAnticipo(String? value) {
    final errorMonto = _validarMontoOpcional(value);
    if (errorMonto != null) {
      return errorMonto;
    }
    if (value != null && value.trim().isNotEmpty) {
      final costo = double.tryParse(_costoController.text);
      final anticipo = double.tryParse(value);
      if (costo != null && anticipo != null && anticipo > costo) {
        return 'El anticipo no puede ser mayor que el costo';
      }
    }
    return null;
  }

  void _guardar() {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final nota = _notaController.text.trim();
    final pedido = PedidoProducto(
      id: 'p${(mockPedidosProductos.length + 1).toString().padLeft(3, '0')}',
      cliente: _clienteController.text.trim(),
      telefono: _telefonoController.text.trim(),
      producto: _productoController.text.trim(),
      fechaSolicitada: _fechaSolicitada,
      usuarioCreador: usuarioDemo,
      estado: EstadoPedido.pendiente,
      costo: double.tryParse(_costoController.text),
      anticipo: double.tryParse(_anticipoController.text),
      nota: nota.isEmpty ? null : nota,
    );
    Navigator.pop(context, pedido);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo Pedido')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                validator: _validarMontoOpcional,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: _decoration('Costo (opcional)', Icons.attach_money),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _anticipoController,
                validator: _validarAnticipo,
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
                label: const Text('Guardar'),
              ),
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

String _formatoFecha(DateTime fecha) {
  final d = fecha.day.toString().padLeft(2, '0');
  final m = fecha.month.toString().padLeft(2, '0');
  return '$d/$m/${fecha.year}';
}