import 'package:flutter/material.dart';

import '../models/abono.dart';
import '../theme/app_colors.dart';

class AbonoPedidoScreen extends StatefulWidget {
  const AbonoPedidoScreen({super.key});

  @override
  State<AbonoPedidoScreen> createState() => _AbonoPedidoScreenState();
}

class _AbonoPedidoScreenState extends State<AbonoPedidoScreen> {
  final _formKey = GlobalKey<FormState>();
  final _montoController = TextEditingController();
  final _fechaController = TextEditingController(
    text: _formatoFecha(DateTime.now()),
  );
  late DateTime _fecha;

  @override
  void initState() {
    super.initState();
    _fecha = DateTime.now();
  }

  @override
  void dispose() {
    _montoController.dispose();
    _fechaController.dispose();
    super.dispose();
  }

  Future<void> _seleccionarFecha() async {
    final fecha = await showDatePicker(
      context: context,
      initialDate: _fecha,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (fecha != null) {
      setState(() {
        _fecha = fecha;
        _fechaController.text = _formatoFecha(fecha);
      });
    }
  }

  String? _validarMonto(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Este campo es obligatorio';
    }
    final monto = double.tryParse(value.trim());
    if (monto == null) {
      return 'Ingresa un número válido';
    }
    if (monto <= 0) {
      return 'Debe ser mayor a 0';
    }
    return null;
  }

  void _guardar() {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final abono = Abono(
      fecha: _fecha,
      monto: double.parse(_montoController.text.trim()),
    );
    Navigator.pop(context, abono);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo Abono')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _fechaController,
                readOnly: true,
                onTap: _seleccionarFecha,
                decoration: _decoration(
                  'Fecha del abono',
                  Icons.calendar_today_outlined,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _montoController,
                validator: _validarMonto,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: _decoration('Monto', Icons.attach_money),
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
