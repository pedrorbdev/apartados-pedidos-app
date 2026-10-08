import 'package:flutter/material.dart';

import '../data/reloj.dart';
import '../data/sesion.dart';
import '../models/pedido_producto.dart';
import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart';
import '../widgets/decoracion_campo.dart';
import '../widgets/validacion_pedido.dart';

class NuevoPedidoProductoScreen extends StatefulWidget {
  const NuevoPedidoProductoScreen({super.key});

  @override
  State<NuevoPedidoProductoScreen> createState() =>
      _NuevoPedidoProductoScreenState();
}

class _NuevoPedidoProductoScreenState extends State<NuevoPedidoProductoScreen>
    with ConfirmarSalida {
  final _formKey = GlobalKey<FormState>();
  final _costoKey = GlobalKey<FormFieldState<String>>();
  final _anticipoKey = GlobalKey<FormFieldState<String>>();
  final _clienteController = TextEditingController();
  final _telefonoController = TextEditingController();
  final _productoController = TextEditingController();
  final _costoController = TextEditingController();
  final _anticipoController = TextEditingController();
  final _notaController = TextEditingController();
  late final TextEditingController _fechaController;
  late DateTime _fechaInicial;
  late DateTime _fechaSolicitada;
  bool _conTexto = false;

  @override
  bool get hayCambios => _conTexto || _fechaSolicitada != _fechaInicial;

  List<TextEditingController> get _campos => [
    _clienteController,
    _telefonoController,
    _productoController,
    _costoController,
    _anticipoController,
    _notaController,
  ];

  bool get _tieneTexto =>
      _campos.any((controller) => controller.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    // El día que arranca el formulario es el de la zona compartida: en un
    // dispositivo mal configurado, `DateTime.now()` abriría el picker en el
    // día vecino y el pedido quedaría fechado un día antes o después.
    _fechaInicial = ahoraEnZonaBase();
    _fechaSolicitada = _fechaInicial;
    _fechaController = TextEditingController(
      text: formatearFecha(_fechaSolicitada),
    );
    for (final controller in _campos) {
      controller.addListener(_alEscribir);
    }
    _costoController.addListener(_revalidarAnticipo);
    _anticipoController.addListener(_revalidarCosto);
  }

  void _alEscribir() {
    final conTexto = _tieneTexto;
    if (conTexto != _conTexto) {
      setState(() => _conTexto = conTexto);
    }
  }

  void _revalidarAnticipo() => _anticipoKey.currentState?.validate();

  void _revalidarCosto() => _costoKey.currentState?.validate();

  @override
  void dispose() {
    for (final controller in _campos) {
      controller
        ..removeListener(_alEscribir)
        ..dispose();
    }
    _costoController.removeListener(_revalidarAnticipo);
    _anticipoController.removeListener(_revalidarCosto);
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
        _fechaController.text = formatearFecha(fecha);
      });
    }
  }

  String? _validarCosto(String? value) {
    return validarCostoSinSaldoNegativo(
      valorCosto: value,
      valorAnticipo: _anticipoController.text,
      totalAbonado: 0,
    );
  }

  String? _validarAnticipo(String? value) {
    return validarAnticipoSinSaldoNegativo(
      valorCosto: _costoController.text,
      valorAnticipo: value,
      totalAbonado: 0,
    );
  }

  bool _validarFormulario() {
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
    }
    return valido;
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
    if (!_validarFormulario()) {
      return;
    }
    final nota = _notaController.text.trim();
    // SPEC 18: el `id` va vacío a propósito. Este modelo es un borrador; el
    // id lo pone la fuente al guardarlo —`gen_random_uuid()` en Supabase— y la
    // lista usa el que ella devuelve, no éste.
    final pedido = PedidoProducto(
      id: '',
      cliente: _clienteController.text.trim(),
      telefono: _telefonoController.text.trim(),
      producto: _productoController.text.trim(),
      fechaSolicitada: _fechaSolicitada,
      usuarioCreador: nombreUsuarioActual(),
      estado: EstadoPedido.pendiente,
      costo: parseMonto(_costoController.text),
      anticipo: parseMonto(_anticipoController.text),
      nota: nota.isEmpty ? null : nota,
    );
    await popRoute(pedido);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo Pedido')),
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
                controller: _clienteController,
                validator: validarObligatorio,
                errorBuilder: errorReservado,
                textCapitalization: TextCapitalization.words,
                decoration: decoracionCampo('Cliente', Icons.person_outline),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _telefonoController,
                validator: validarTelefono,
                errorBuilder: errorReservado,
                keyboardType: TextInputType.phone,
                decoration: decoracionCampo('Teléfono', Icons.phone_outlined),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _productoController,
                validator: validarObligatorio,
                errorBuilder: errorReservado,
                textCapitalization: TextCapitalization.sentences,
                decoration: decoracionCampo(
                  'Producto',
                  Icons.shopping_bag_outlined,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _fechaController,
                readOnly: true,
                onTap: _seleccionarFecha,
                decoration: decoracionCampo(
                  'Fecha solicitada',
                  Icons.calendar_today_outlined,
                  reservaError: false,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: _anticipoKey,
                controller: _anticipoController,
                validator: _validarAnticipo,
                errorBuilder: errorReservado,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: decoracionCampo(
                  'Anticipo (opcional)',
                  Icons.payments_outlined,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: _costoKey,
                controller: _costoController,
                validator: _validarCosto,
                errorBuilder: errorReservado,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: decoracionCampo(
                  'Costo (opcional)',
                  Icons.attach_money,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _notaController,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 3,
                decoration: decoracionCampo(
                  'Nota (opcional)',
                  Icons.notes_outlined,
                  reservaError: false,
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
}
