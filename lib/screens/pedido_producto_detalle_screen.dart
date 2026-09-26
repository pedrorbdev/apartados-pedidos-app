import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/abono.dart';
import '../models/pedido_producto.dart';
import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart';
import '../widgets/dialogo_confirmacion.dart';
import '../widgets/validacion_pedido.dart';
import 'abono_pedido_screen.dart';

class PedidoProductoDetalleScreen extends StatefulWidget {
  const PedidoProductoDetalleScreen({super.key, required this.pedido});

  final PedidoProducto pedido;

  @override
  State<PedidoProductoDetalleScreen> createState() =>
      _PedidoProductoDetalleScreenState();
}

class _PedidoProductoDetalleScreenState
    extends State<PedidoProductoDetalleScreen>
    with ConfirmarSalida {
  final _formKey = GlobalKey<FormState>();
  final _costoKey = GlobalKey<FormFieldState<String>>();
  final _anticipoKey = GlobalKey<FormFieldState<String>>();
  late final TextEditingController _clienteController;
  late final TextEditingController _telefonoController;
  late final TextEditingController _productoController;
  late final TextEditingController _costoController;
  late final TextEditingController _anticipoController;
  late final TextEditingController _notaController;
  late final TextEditingController _fechaController;
  late PedidoProducto _pedido;
  late DateTime _fechaSolicitada;
  late final DateTime _fechaInicial;
  late final EstadoPedido _estadoInicial;
  late final List<Abono> _abonosInicial;
  late final String _clienteInicial;
  late final String _telefonoInicial;
  late final String _productoInicial;
  late final String _costoInicial;
  late final String _anticipoInicial;
  late final String _notaInicial;
  bool _camposModificados = false;

  List<TextEditingController> get _campos => [
    _clienteController,
    _telefonoController,
    _productoController,
    _costoController,
    _anticipoController,
    _notaController,
  ];

  bool get _hayCamposModificados =>
      _clienteController.text != _clienteInicial ||
      _telefonoController.text != _telefonoInicial ||
      _productoController.text != _productoInicial ||
      _costoController.text != _costoInicial ||
      _anticipoController.text != _anticipoInicial ||
      _notaController.text != _notaInicial;

  @override
  bool get hayCambios =>
      _camposModificados ||
      _fechaSolicitada != _fechaInicial ||
      _pedido.estado != _estadoInicial ||
      !listEquals(_abonosInicial, _pedido.abonos);

  void _alEditarCampos() {
    final modificados = _hayCamposModificados;
    if (modificados != _camposModificados) {
      setState(() => _camposModificados = modificados);
    }
  }

  void _revalidarAnticipo() => _anticipoKey.currentState?.validate();

  void _revalidarCosto() => _costoKey.currentState?.validate();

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
      text: _pedido.anticipo == null
          ? ''
          : _pedido.anticipo!.toStringAsFixed(2),
    );
    _notaController = TextEditingController(text: _pedido.nota ?? '');
    _fechaController = TextEditingController(
      text: formatearFecha(_fechaSolicitada),
    );
    _fechaInicial = _fechaSolicitada;
    _estadoInicial = _pedido.estado;
    _abonosInicial = _pedido.abonos;
    _clienteInicial = _clienteController.text;
    _telefonoInicial = _telefonoController.text;
    _productoInicial = _productoController.text;
    _costoInicial = _costoController.text;
    _anticipoInicial = _anticipoController.text;
    _notaInicial = _notaController.text;
    for (final controller in _campos) {
      controller.addListener(_alEditarCampos);
    }
    _costoController.addListener(_revalidarAnticipo);
    _anticipoController.addListener(_revalidarCosto);
  }

  @override
  void dispose() {
    for (final controller in _campos) {
      controller
        ..removeListener(_alEditarCampos)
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
      totalAbonado: _pedido.totalAbonado,
    );
  }

  String? _validarAnticipo(String? value) {
    return validarAnticipoSinSaldoNegativo(
      valorCosto: _costoController.text,
      valorAnticipo: value,
      totalAbonado: _pedido.totalAbonado,
    );
  }

  bool _validarFormulario() {
    final valido = _formKey.currentState?.validate() ?? false;
    if (!valido) {
      _desplazarAlPrimerError();
      _mostrarAviso('Revisa los campos marcados antes de guardar');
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

  void _mostrarAviso(String mensaje) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(mensaje),
          backgroundColor: AppColors.alert,
        ),
      );
  }

  Future<void> _eliminarAbono(int indice) async {
    final abono = _pedido.abonos[indice];
    final saldoAntes = _pedido.saldo;
    final detalle = saldoAntes == null
        ? 'El pedido no tiene costo definido, así que el saldo no cambia.'
        : 'El saldo pendiente pasará de ${formatearMonto(saldoAntes)} a '
              '${formatearMonto(saldoAntes + abono.monto)}. '
              'Esta acción no se puede deshacer.';
    final confirmado = await confirmarAccion(
      context,
      titulo: '¿Eliminar este abono?',
      mensaje:
          'Se eliminará el abono de ${formatearMonto(abono.monto)} '
          'del ${formatearFecha(abono.fecha)}.',
      detalle: detalle,
      textoConfirmar: 'Sí, eliminar',
      icono: Icons.delete_outline,
    );
    if (!confirmado || !mounted) {
      return;
    }
    final abonos = [..._pedido.abonos]..removeAt(indice);
    setState(() => _pedido = _pedido.copyWith(abonos: abonos));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Abono de ${formatearMonto(abono.monto)} eliminado'),
        ),
      );
  }

  Future<void> _agregarAbono() async {
    final abono = await Navigator.push<Abono>(
      context,
      MaterialPageRoute(
        builder: (context) =>
            AbonoPedidoScreen(saldoDisponible: _pedido.topeAbono),
      ),
    );
    if (abono == null || !mounted) {
      return;
    }
    final saldoActual = _pedido.topeAbono;
    if (saldoActual != null && abono.monto > saldoActual) {
      _mostrarAviso(
        'El abono de ${formatearMonto(abono.monto)} supera el saldo '
        'pendiente de ${formatearMonto(saldoActual)}',
      );
      return;
    }
    setState(
      () => _pedido = _pedido.copyWith(abonos: [..._pedido.abonos, abono]),
    );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Abono de ${formatearMonto(abono.monto)} registrado'),
        ),
      );
  }

  Future<void> _confirmarCambioEstado(EstadoPedido nuevoEstado) async {
    final esEntrega = nuevoEstado == EstadoPedido.entregado;
    final confirmado = await confirmarAccion(
      context,
      titulo: esEntrega ? '¿Marcar como entregado?' : '¿Cancelar este pedido?',
      mensaje: esEntrega
          ? 'El pedido de ${_pedido.cliente} quedará como entregado.'
          : 'El pedido de ${_pedido.cliente} quedará como cancelado.',
      detalle: esEntrega
          ? 'Dejará de admitir abonos y no se puede volver a un estado '
                'pendiente.'
          : 'Dejará de admitir abonos, pero conserva todo su historial.',
      textoConfirmar: esEntrega ? 'Sí, entregado' : 'Sí, cancelar',
      icono: esEntrega
          ? Icons.check_circle_outline
          : Icons.cancel_outlined,
      color: esEntrega ? AppColors.primary : AppColors.alert,
    );
    if (!confirmado || !mounted) {
      return;
    }
    setState(() => _pedido = _pedido.copyWith(estado: nuevoEstado));
  }

  Future<void> _guardar() async {
    if (!_validarFormulario()) {
      return;
    }
    final nota = _notaController.text.trim();
    await popRoute(
      _pedido.copyWith(
        cliente: _clienteController.text.trim(),
        telefono: _telefonoController.text.trim(),
        producto: _productoController.text.trim(),
        fechaSolicitada: _fechaSolicitada,
        costo: parseMonto(_costoController.text),
        anticipo: parseMonto(_anticipoController.text),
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
          canPop: popScopeCanPop,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          onPopInvokedWithResult: onPopInvoked,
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
                            Icons.phone_outlined,
                            size: 16,
                            color: AppColors.text,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _pedido.telefono ?? 'Sin teléfono',
                            style: TextStyle(
                              color: _pedido.telefono == null
                                  ? AppColors.text.withValues(alpha: 0.6)
                                  : AppColors.text,
                            ),
                          ),
                        ],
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
              _ResumenFinancieroCard(pedido: _pedido),
              const SizedBox(height: 16),
              _AbonosCard(
                pedido: _pedido,
                onAgregar: _pedido.esCerrado ? null : _agregarAbono,
                onEliminar: _pedido.esCerrado ? null : _eliminarAbono,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _clienteController,
                validator: validarObligatorio,
                textCapitalization: TextCapitalization.words,
                decoration: _decoration('Cliente', Icons.person_outline),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _telefonoController,
                validator: validarObligatorio,
                keyboardType: TextInputType.phone,
                decoration: _decoration('Teléfono', Icons.phone_outlined),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _productoController,
                validator: validarObligatorio,
                textCapitalization: TextCapitalization.sentences,
                decoration: _decoration(
                  'Producto',
                  Icons.shopping_bag_outlined,
                ),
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
                key: _costoKey,
                controller: _costoController,
                validator: _validarCosto,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: _decoration('Costo (opcional)', Icons.attach_money),
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: _anticipoKey,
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
                decoration: _decoration(
                  'Nota (opcional)',
                  Icons.notes_outlined,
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
                label: const Text('Guardar cambios'),
              ),
              if (!_pedido.esCerrado) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () =>
                      _confirmarCambioEstado(EstadoPedido.entregado),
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
                  onPressed: () =>
                      _confirmarCambioEstado(EstadoPedido.cancelado),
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

class _ResumenFinancieroCard extends StatelessWidget {
  const _ResumenFinancieroCard({required this.pedido});

  final PedidoProducto pedido;

  @override
  Widget build(BuildContext context) {
    final saldo = pedido.saldo;
    final etiquetaSaldo = switch (saldo) {
      null => null,
      final valor when valor < 0 => 'Saldo a favor del cliente',
      final valor when valor == 0 => 'Estado de cuenta',
      _ => 'Saldo pendiente',
    };
    return Card(
      elevation: 0,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Resumen financiero',
              style: TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 12),
            if (saldo == null) ...[
              const Text(
                'Sin costo definido',
                style: TextStyle(
                  color: AppColors.alert,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
            ] else
              _FilaResumen(
                etiqueta: 'Costo',
                valor: formatearMonto(pedido.costo!),
              ),
            _FilaResumen(
              etiqueta: 'Anticipo',
              valor: pedido.anticipo == null
                  ? 'Sin anticipo'
                  : formatearMonto(pedido.anticipo!),
            ),
            _FilaResumen(
              etiqueta: 'Total abonado',
              valor: formatearMonto(pedido.totalAbonado),
            ),
            if (saldo != null)
              _FilaResumen(
                etiqueta: etiquetaSaldo!,
                valor: saldo < 0
                    ? formatearMonto(saldo.abs())
                    : formatearMonto(saldo),
                destacado: true,
                color: saldo <= 0 ? AppColors.alert : AppColors.primary,
              ),
            if (pedido.saldoNegativo) ...[
              const SizedBox(height: 8),
              const _AvisoResumen(
                texto:
                    'Hay más dinero pagado que el costo del pedido. Ajusta el '
                    'costo, el anticipo o elimina abonos para cuadrarlo.',
              ),
            ] else if (saldo == 0 && pedido.costo != null) ...[
              const SizedBox(height: 8),
              const _AvisoResumen(
                texto: 'El pedido está pagado por completo.',
                color: AppColors.primary,
                icono: Icons.check_circle_outline,
              ),
            ] else if (saldo == null && pedido.abonos.isNotEmpty) ...[
              const SizedBox(height: 8),
              const _AvisoResumen(
                texto:
                    'El pedido no tiene costo definido, los abonos solo se '
                    'acumulan.',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AvisoResumen extends StatelessWidget {
  const _AvisoResumen({
    required this.texto,
    this.color = AppColors.alert,
    this.icono = Icons.warning_amber_rounded,
  });

  final String texto;
  final Color color;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texto,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilaResumen extends StatelessWidget {
  const _FilaResumen({
    required this.etiqueta,
    required this.valor,
    this.destacado = false,
    this.color,
  });

  final String etiqueta;
  final String valor;
  final bool destacado;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            etiqueta,
            style: TextStyle(
              color: AppColors.text,
              fontWeight: destacado ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            valor,
            style: TextStyle(
              color: color ?? AppColors.text,
              fontWeight: destacado ? FontWeight.bold : FontWeight.normal,
              fontSize: destacado ? 16 : 14,
            ),
          ),
        ],
      ),
    );
  }
}

class _AbonosCard extends StatelessWidget {
  const _AbonosCard({
    required this.pedido,
    required this.onAgregar,
    required this.onEliminar,
  });

  final PedidoProducto pedido;
  final VoidCallback? onAgregar;
  final void Function(int indice)? onEliminar;

  @override
  Widget build(BuildContext context) {
    final abonos = pedido.abonos.asMap().entries.toList()
      ..sort((a, b) => b.value.fecha.compareTo(a.value.fecha));

    return Card(
      elevation: 0,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Abonos (${abonos.length})',
              style: const TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 12),
            if (abonos.isEmpty)
              const Text(
                'Sin abonos registrados',
                style: TextStyle(color: AppColors.text),
              )
            else
              for (final entrada in abonos)
                _FilaAbono(
                  abono: entrada.value,
                  onEliminar: onEliminar == null
                      ? null
                      : () => onEliminar!(entrada.key),
                ),
            if (onAgregar != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onAgregar,
                style: OutlinedButton.styleFrom(
                  backgroundColor: AppColors.secondary,
                  foregroundColor: AppColors.text,
                  side: const BorderSide(color: AppColors.secondary),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                ),
                icon: const Icon(Icons.add_circle_outline),
                label: const Text('Agregar abono'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilaAbono extends StatelessWidget {
  const _FilaAbono({required this.abono, required this.onEliminar});

  final Abono abono;
  final VoidCallback? onEliminar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(
                Icons.payments_outlined,
                size: 16,
                color: AppColors.text,
              ),
              const SizedBox(width: 4),
              Text(
                formatearFecha(abono.fecha),
                style: const TextStyle(color: AppColors.text),
              ),
            ],
          ),
          Text(
            formatearMonto(abono.monto),
            style: const TextStyle(
              color: AppColors.text,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (onEliminar != null)
            IconButton(
              onPressed: onEliminar,
              icon: const Icon(Icons.delete_outline),
              color: AppColors.alert,
              tooltip: 'Eliminar abono',
            ),
        ],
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
