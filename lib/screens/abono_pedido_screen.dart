import 'package:flutter/material.dart';

import '../models/abono.dart';
import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart';

class AbonoPedidoScreen extends StatefulWidget {
  const AbonoPedidoScreen({super.key});

  @override
  State<AbonoPedidoScreen> createState() => _AbonoPedidoScreenState();
}

class _AbonoPedidoScreenState extends State<AbonoPedidoScreen>
    with ConfirmarSalida {
  final _formKey = GlobalKey<FormState>();
  final _montoController = TextEditingController();
  late final TextEditingController _fechaController;
  late DateTime _fechaInicial;
  late DateTime _fecha;
  bool _conTexto = false;

  @override
  bool get hayCambios => _conTexto || _fecha != _fechaInicial;

  @override
  void initState() {
    super.initState();
    _fechaInicial = DateTime.now();
    _fecha = _fechaInicial;
    _fechaController = TextEditingController(text: _formatoFecha(_fecha));
    _montoController.addListener(_alEscribir);
  }

  void _alEscribir() {
    final conTexto = _montoController.text.trim().isNotEmpty;
    if (conTexto != _conTexto) {
      setState(() => _conTexto = conTexto);
    }
  }

  @override
  void dispose() {
    _montoController
      ..removeListener(_alEscribir)
      ..dispose();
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

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final abono = Abono(
      fecha: _fecha,
      monto: double.parse(_montoController.text.trim()),
    );
    await popRoute(abono);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo Abono')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          canPop: popScopeCanPop,
          onPopInvokedWithResult: onPopInvoked,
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
