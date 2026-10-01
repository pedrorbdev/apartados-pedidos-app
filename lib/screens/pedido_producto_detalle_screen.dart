import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/abono.dart';
import '../models/pedido_producto.dart';
import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart';
import '../widgets/decoracion_campo.dart';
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

  // Sin costo definido `topeAbono` es null y el pedido sigue admitiendo abonos;
  // con el saldo cubierto el tope es 0 y no hay nada más que cobrar.
  bool get _puedeAgregarAbono => !_pedido.esCerrado && _pedido.topeAbono != 0;

  // SPEC 17: el resumen y los abonos no cambian al escribir en un campo, pero
  // se recreaban en cada `build` y eso los marcaba como sucios. Guardar la
  // instancia ya construida y devolverla tal cual mientras el pedido no cambie
  // hace que `updateChild` las reuse y sus elementos no se reconstruyan.
  //
  // El precio es que una tarjeta cacheada no vuelve a leer el tema ni la escala
  // de texto: si el sistema los cambiara con la pantalla abierta, el resumen
  // quedaría viejo hasta el próximo cambio de pedido. Aceptable porque la app
  // tiene un solo tema fijo (`AppColors`) y ninguna pantalla cambia de tema en
  // vivo.
  Widget? _resumen;
  Widget? _abonos;

  /// Los abonos de `_pedido`, ordenados por fecha descendente y con su índice
  /// original para el borrado. Ordenarlos acá y no en `_AbonosCard` evita
  /// recomputar el orden en cada reconstrucción de la pantalla.
  List<MapEntry<int, Abono>> _abonosOrdenados(List<Abono> abonos) {
    final cache = _ordenAbonos;
    if (cache != null && identical(cache.origen, abonos)) {
      return cache.ordenados;
    }
    final ordenados = abonos.asMap().entries.toList()
      ..sort((a, b) => b.value.fecha.compareTo(a.value.fecha));
    _ordenAbonos = (origen: abonos, ordenados: ordenados);
    return ordenados;
  }

  ({List<Abono> origen, List<MapEntry<int, Abono>> ordenados})? _ordenAbonos;

  Widget _construirResumen() => _resumen ??= _ResumenFinancieroCard(
    key: const Key('resumen-financiero'),
    pedido: _pedido,
  );

  Widget _construirAbonos() => _abonos ??= _AbonosCard(
    key: const Key('abonos'),
    abonos: _abonosOrdenados(_pedido.abonos),
    onAgregar: _puedeAgregarAbono ? _agregarAbono : null,
    onEliminar: _pedido.esCerrado ? null : _eliminarAbono,
  );

  void _invalidarCachesDePedido() {
    _resumen = null;
    _abonos = null;
    _ordenAbonos = null;
  }

  void _alEditarCampos() {
    final modificados = _hayCamposModificados;
    if (modificados != _camposModificados) {
      setState(() => _camposModificados = modificados);
    }
  }

  /// SPEC 17: el listener de un controller dispara en cada tecla, y `validate()`
  /// es un `setState` extra sobre el campo vecino. Estos dos son el monto que
  /// se validó por última vez, ya interpretado con [parseMonto], y sirven para
  /// no repetir la validación cruzada cuando la tecla no cambió el monto: un
  /// punto o un cero de más escriben distinto y valen igual.
  ///
  /// El error sigue apareciendo en el mismo momento: si el monto cambió se
  /// revalida siempre, así que escribir "150" desde vacío revalida en cada
  /// dígito, que es lo que hay que ver.
  double? _costoValidado;
  double? _anticipoValidado;

  void _revalidarAnticipo() {
    final costo = parseMonto(_costoController.text);
    if (costo == _costoValidado) {
      return;
    }
    _costoValidado = costo;
    _anticipoKey.currentState?.validate();
  }

  void _revalidarCosto() {
    final anticipo = parseMonto(_anticipoController.text);
    if (anticipo == _anticipoValidado) {
      return;
    }
    _anticipoValidado = anticipo;
    _costoKey.currentState?.validate();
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
        SnackBar(content: Text(mensaje), backgroundColor: AppColors.alert),
      );
  }

  Future<void> _eliminarAbono(int indice) async {
    final abono = _pedido.abonos[indice];
    final confirmado = await confirmarAccion(
      context,
      titulo: '¿Eliminar este abono?',
      mensaje:
          'Se eliminará el abono de ${formatearMonto(abono.monto)} '
          'del ${formatearFecha(abono.fecha)}.',
      textoConfirmar: 'Sí, eliminar',
      icono: Icons.delete_outline,
    );
    if (!confirmado || !mounted) {
      return;
    }
    final abonos = [..._pedido.abonos]..removeAt(indice);
    setState(() {
      _pedido = _pedido.copyWith(abonos: abonos);
      _invalidarCachesDePedido();
    });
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
    final estadoAntes = _pedido.estadoEfectivo;
    setState(() {
      _pedido = _pedido.copyWith(abonos: [..._pedido.abonos, abono]);
      _invalidarCachesDePedido();
    });
    final monto = formatearMonto(abono.monto);
    final sePago =
        estadoAntes != EstadoPedido.pagado &&
        _pedido.estadoEfectivo == EstadoPedido.pagado;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            sePago
                ? 'Abono de $monto registrado. '
                      'El pedido quedó pagado por completo.'
                : 'Abono de $monto registrado',
          ),
          backgroundColor: sePago ? AppColors.primary : null,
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
      textoConfirmar: esEntrega ? 'Sí, entregado' : 'Sí, cancelar',
      icono: esEntrega ? Icons.check_circle_outline : Icons.cancel_outlined,
      color: esEntrega ? AppColors.primary : AppColors.alert,
    );
    if (!confirmado || !mounted) {
      return;
    }
    setState(() {
      _pedido = _pedido.copyWith(
        estado: nuevoEstado,
        fechaCierre: DateTime.now(),
      );
      _invalidarCachesDePedido();
    });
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
            child: Center(child: _EstadoBadge(estado: _pedido.estadoEfectivo)),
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
              _construirResumen(),
              const SizedBox(height: 16),
              _construirAbonos(),
              const SizedBox(height: 16),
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
                validator: validarObligatorio,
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
}

class _ResumenFinancieroCard extends StatelessWidget {
  const _ResumenFinancieroCard({super.key, required this.pedido});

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
                color: saldo < 0 ? AppColors.alert : AppColors.primary,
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
    super.key,
    required this.abonos,
    required this.onAgregar,
    required this.onEliminar,
  });

  /// Ya ordenados por fecha descendente. Ordenarlos acá los volvería a
  /// recomputar en cada reconstrucción de la pantalla, que es exactamente lo
  /// que este widget existe para no hacer.
  final List<MapEntry<int, Abono>> abonos;

  final VoidCallback? onAgregar;
  final void Function(int indice)? onEliminar;

  @override
  Widget build(BuildContext context) {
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
                  backgroundColor: AppColors.surface,
                  foregroundColor: AppColors.secondary,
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: estado.color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        estado.label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
