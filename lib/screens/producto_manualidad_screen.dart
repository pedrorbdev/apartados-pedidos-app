import 'package:flutter/material.dart';

import '../models/producto_manualidad.dart';
import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart';
import '../widgets/validacion_pedido.dart';

class ProductoManualidadScreen extends StatefulWidget {
  const ProductoManualidadScreen({
    super.key,
    this.producto,
    this.costoObligatorio = false,
  });

  final ProductoManualidad? producto;
  final bool costoObligatorio;

  @override
  State<ProductoManualidadScreen> createState() =>
      _ProductoManualidadScreenState();
}

class _ProductoManualidadScreenState extends State<ProductoManualidadScreen>
    with ConfirmarSalida {
  final _formKey = GlobalKey<FormState>();
  final _nombreController = TextEditingController();
  final _costoController = TextEditingController();
  final _notaController = TextEditingController();
  late final String _nombreInicial;
  late final String _costoInicial;
  late final String _notaInicial;
  bool _cambio = false;

  bool get _cambioActual =>
      _nombreController.text != _nombreInicial ||
      _costoController.text != _costoInicial ||
      _notaController.text != _notaInicial;

  @override
  bool get hayCambios => _cambio;

  @override
  void initState() {
    super.initState();
    final producto = widget.producto;
    _nombreController.text = producto?.nombre ?? '';
    _costoController.text = producto?.costo == null
        ? ''
        : producto!.costo!.toStringAsFixed(2);
    _notaController.text = producto?.nota ?? '';
    _nombreInicial = _nombreController.text;
    _costoInicial = _costoController.text;
    _notaInicial = _notaController.text;
    for (final controller in _campos) {
      controller.addListener(_alEscribir);
    }
  }

  List<TextEditingController> get _campos => [
    _nombreController,
    _costoController,
    _notaController,
  ];

  void _alEscribir() {
    final cambio = _cambioActual;
    if (cambio != _cambio) {
      setState(() => _cambio = cambio);
    }
  }

  @override
  void dispose() {
    for (final controller in _campos) {
      controller
        ..removeListener(_alEscribir)
        ..dispose();
    }
    super.dispose();
  }

  String? _validarCosto(String? value) {
    if (widget.costoObligatorio) {
      final costo = parseMonto(value);
      if (costo == null || costo == 0) {
        return 'Ingresa el costo del producto';
      }
    }
    return validarMontoOpcional(value);
  }

  void _desplazarAlPrimerError() {
    final campos = _formKey.currentState?.fields ?? const [];
    for (final campo in campos) {
      if (campo.hasError) {
        Scrollable.ensureVisible(
          campo.context,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          alignment: 0.2,
        );
        return;
      }
    }
  }

  Future<void> _guardar() async {
    final valido = _formKey.currentState?.validate() ?? false;
    if (!valido) {
      _desplazarAlPrimerError();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Revisa los campos marcados antes de guardar'),
            backgroundColor: AppColors.alert,
          ),
        );
      return;
    }
    final producto = ProductoManualidad(
      nombre: _nombreController.text.trim(),
      costo: parseMonto(_costoController.text),
      nota: _notaController.text.trim(),
    );
    await popRoute(producto);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.producto == null ? 'Nuevo Producto' : 'Editar Producto',
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          canPop: popScopeCanPop,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          onPopInvokedWithResult: onPopInvoked,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _nombreController,
                validator: validarObligatorio,
                textCapitalization: TextCapitalization.sentences,
                decoration: _decoration(
                  'Nombre del producto',
                  Icons.handyman_outlined,
                  helper: 'Ej. pulsera de plata',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _costoController,
                validator: _validarCosto,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: _decoration(
                  widget.costoObligatorio ? 'Costo' : 'Costo (opcional)',
                  Icons.attach_money,
                  helper: 'Ej. 1500.50',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _notaController,
                minLines: 2,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: _decoration(
                  'Nota (opcional)',
                  Icons.notes_outlined,
                  helper: 'Detalles del trabajo para este producto',
                  multilinea: true,
                ),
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

  InputDecoration _decoration(
    String label,
    IconData icon, {
    String? helper,
    bool multilinea = false,
  }) {
    return InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 1,
      prefixIcon: Icon(icon, color: AppColors.primary),
      filled: true,
      fillColor: Colors.white,
      alignLabelWithHint: multilinea,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }
}
