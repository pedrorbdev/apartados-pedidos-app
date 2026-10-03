import 'package:flutter/material.dart';

import '../widgets/decoracion_campo.dart';

import '../models/abono.dart';
import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart';
import '../widgets/validacion_pedido.dart';

class AbonoPedidoScreen extends StatefulWidget {
  const AbonoPedidoScreen({super.key, this.saldoDisponible});

  final double? saldoDisponible;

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
    final hoy = DateTime.now();
    // `_fecha` arranca a medianoche, como lo devuelve el selector, así que
    // `_fechaInicial` también se recorta a su día: si conservara la hora,
    // volver a elegir el mismo día en el selector marcaría `hayCambios` y
    // pediría descartar cambios sin que nada haya cambiado.
    _fechaInicial = DateTime(hoy.year, hoy.month, hoy.day);
    _fecha = _fechaInicial;
    _fechaController = TextEditingController(text: formatearFecha(_fecha));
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
    final hoy = DateTime.now();
    final fecha = await showDatePicker(
      context: context,
      initialDate: _fecha,
      firstDate: DateTime(hoy.year, hoy.month, hoy.day),
      lastDate: DateTime(2030),
    );
    if (fecha != null) {
      setState(() {
        _fecha = fecha;
        _fechaController.text = formatearFecha(fecha);
      });
    }
  }

  String? _validarFecha(String? value) => validarAbonoFechaNoPasada(_fecha);

  String? _validarMonto(String? value) {
    return validarAbonoContrahSaldo(
      valorMonto: value,
      saldoDisponible: widget.saldoDisponible,
    );
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) {
      _mostrarAviso('Revisa los campos marcados antes de guardar');
      return;
    }
    final abono = Abono(
      fecha: _fecha,
      monto: parseMonto(_montoController.text)!,
    );
    await popRoute(abono);
  }

  void _mostrarAviso(String mensaje) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(mensaje), backgroundColor: AppColors.alert),
      );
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
          autovalidateMode: AutovalidateMode.onUserInteraction,
          onPopInvokedWithResult: onPopInvoked,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SaldoDisponibleCard(saldoDisponible: widget.saldoDisponible),
              const SizedBox(height: 16),
              TextFormField(
                controller: _fechaController,
                readOnly: true,
                onTap: _seleccionarFecha,
                validator: _validarFecha,
                errorBuilder: errorReservado,
                decoration: decoracionCampo(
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
    return decoracionCampo(label, icon, reservaError: false);
  }
}

class _SaldoDisponibleCard extends StatelessWidget {
  const _SaldoDisponibleCard({required this.saldoDisponible});

  final double? saldoDisponible;

  @override
  Widget build(BuildContext context) {
    final sinTope = saldoDisponible == null;
    final cubierto = !sinTope && saldoDisponible! <= 0;
    final color = sinTope || cubierto ? AppColors.alert : AppColors.primary;
    final mensaje = sinTope
        ? 'Este pedido no tiene costo definido, los abonos se acumulan.'
        : cubierto
        ? 'El pedido ya está liquidado, no admite más abonos.'
        : 'Saldo pendiente: ${formatearMonto(saldoDisponible!)}';
    return Card(
      elevation: 0,
      color: color.withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              sinTope
                  ? Icons.info_outline
                  : Icons.account_balance_wallet_outlined,
              color: color,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                mensaje,
                style: TextStyle(color: color, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
