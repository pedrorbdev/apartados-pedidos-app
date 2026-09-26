import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/abono.dart';
import '../models/pedido_producto.dart';
import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart';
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
      text: _formatoFecha(_fechaSolicitada),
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
  }

  @override
  void dispose() {
    for (final controller in _campos) {
      controller
        ..removeListener(_alEditarCampos)
        ..dispose();
    }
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

  Future<void> _eliminarAbono(int indice) async {
    final abono = _pedido.abonos[indice];
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar abono'),
        content: Text(
          '¿Confirmas eliminar el abono de $_formatoMonto(abono.monto) '
          'del ${_formatoFecha(abono.fecha)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.alert,
              foregroundColor: Colors.white,
            ),
            child: const Text('Sí, eliminar'),
          ),
        ],
      ),
    );
    if (confirmado != true || !mounted) {
      return;
    }
    final abonos = [..._pedido.abonos]..removeAt(indice);
    setState(() => _pedido = _pedido.copyWith(abonos: abonos));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Abono de $_formatoMonto(abono.monto) eliminado'),
        ),
      );
  }

  Future<void> _agregarAbono() async {
    final abono = await Navigator.push<Abono>(
      context,
      MaterialPageRoute(builder: (context) => const AbonoPedidoScreen()),
    );
    if (abono == null || !mounted) {
      return;
    }
    setState(
      () => _pedido = _pedido.copyWith(abonos: [..._pedido.abonos, abono]),
    );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Abono de $_formatoMonto(abono.monto) registrado'),
        ),
      );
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

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final nota = _notaController.text.trim();
    await popRoute(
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
          canPop: popScopeCanPop,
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
                valor: _formatoMonto(pedido.costo!),
              ),
            _FilaResumen(
              etiqueta: 'Anticipo',
              valor: pedido.anticipo == null
                  ? 'Sin anticipo'
                  : _formatoMonto(pedido.anticipo!),
            ),
            _FilaResumen(
              etiqueta: 'Total abonado',
              valor: _formatoMonto(pedido.totalAbonado),
            ),
            if (saldo != null)
              _FilaResumen(
                etiqueta: 'Saldo',
                valor: _formatoMonto(saldo),
                destacado: true,
                color: saldo <= 0 ? AppColors.alert : AppColors.primary,
              ),
          ],
        ),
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
                _formatoFecha(abono.fecha),
                style: const TextStyle(color: AppColors.text),
              ),
            ],
          ),
          Text(
            _formatoMonto(abono.monto),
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

String _formatoFecha(DateTime fecha) {
  final d = fecha.day.toString().padLeft(2, '0');
  final m = fecha.month.toString().padLeft(2, '0');
  return '$d/$m/${fecha.year}';
}

String _formatoMonto(double monto) => '\$${monto.toStringAsFixed(2)}';
