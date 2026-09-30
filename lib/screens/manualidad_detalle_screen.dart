import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/abono.dart';
import '../models/manualidad.dart';
import '../models/producto_manualidad.dart';
import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart';
import '../widgets/control_imagenes.dart';
import '../widgets/dialogo_confirmacion.dart';
import '../widgets/validacion_pedido.dart';
import 'abono_pedido_screen.dart';
import 'producto_manualidad_screen.dart';

class ManualidadDetalleScreen extends StatefulWidget {
  const ManualidadDetalleScreen({super.key, required this.manualidad});

  final Manualidad manualidad;

  @override
  State<ManualidadDetalleScreen> createState() =>
      _ManualidadDetalleScreenState();
}

class _ManualidadDetalleScreenState extends State<ManualidadDetalleScreen>
    with ConfirmarSalida {
  final _formKey = GlobalKey<FormState>();
  final _productosKey = GlobalKey();
  late final TextEditingController _clienteController;
  late final TextEditingController _telefonoController;
  late final TextEditingController _fechaController;
  late Manualidad _manualidad;
  late DateTime _fechaEntrega;
  late DateTime _fechaInicial;
  late EstadoManualidad _estadoInicial;
  late final String _clienteInicial;
  late final String? _telefonoInicial;
  late final List<ProductoManualidad> _productosInicial;
  late final List<String> _imagenesInicial;
  late final List<Abono> _abonosInicial;
  late final bool _pagadoInicial;
  late final double? _anticipoInicial;
  List<String> _imagenes = <String>[];
  bool _intentoGuardar = false;
  bool _camposModificados = false;

  bool get _pagado => _manualidad.pagado == true;

  double? get _costoTotal => _manualidad.costoCalculado;

  // Con el saldo cubierto el tope es 0 y no hay nada más que cobrar; sin costo
  // definido el tope es null y el trabajo sigue admitiendo abonos. El switch
  // manual cae solo en este caso: con `pagado` encendido `topeAbono` es 0.
  bool get _puedeAgregarAbono =>
      !_manualidad.esCerrado && _manualidad.topeAbono != 0;

  // Borrar el abono es justo lo que devuelve el trabajo a su estado anterior,
  // así que el ícono sobrevive al saldo cubierto. Solo se oculta con el switch
  // manual (un trabajo liquidado por fuera no se toca) o con un estado terminal.
  bool get _puedeEliminarAbono => !_pagado && !_manualidad.esCerrado;

  // El badge y los avisos leen de la copia en edición, no de _manualidad:
  // corregir la fecha de entrega tiene que recalcular el Retrasado en la misma
  // pantalla, sin esperar al guardado. El resto de la copia ya se va mutando
  // con setState, así que solo faltaba la fecha.
  Manualidad get _vista => _manualidad.copyWith(fechaEntrega: _fechaEntrega);

  bool get _faltaCostoPagado => _pagado && (_costoTotal ?? 0) <= 0;

  // null cuando el costo total cubre lo ya pagado; el mensaje se muestra en
  // el SnackBar, la barra de "Costo total" lleva una versión de una línea.
  String? get _detalleCostoNegativo => validarCostoSinSaldoNegativo(
    valorCosto: _costoTotal?.toString(),
    valorAnticipo: _manualidad.anticipo?.toString(),
    totalAbonado: _manualidad.totalAbonado,
  );

  String? get _errorCostoTotal {
    if (!_intentoGuardar) {
      return null;
    }
    if (_faltaCostoPagado) {
      return 'Ingresa el costo de al menos un producto';
    }
    return _detalleCostoNegativo == null
        ? null
        : 'El costo no cubre lo ya pagado';
  }

  @override
  bool get hayCambios =>
      _camposModificados ||
      _fechaEntrega != _fechaInicial ||
      (_manualidad.pagado ?? false) != _pagadoInicial ||
      _manualidad.estado != _estadoInicial ||
      _productosDistintos ||
      !listEquals(_imagenes, _imagenesInicial) ||
      !listEquals(_abonosInicial, _manualidad.abonos);

  bool get _productosDistintos {
    final productos = _manualidad.productos ?? [];
    if (productos.length != _productosInicial.length) {
      return true;
    }
    for (var indice = 0; indice < productos.length; indice++) {
      final actual = productos[indice];
      final inicial = _productosInicial[indice];
      if (actual.nombre != inicial.nombre ||
          actual.costo != inicial.costo ||
          actual.nota != inicial.nota) {
        return true;
      }
    }
    return false;
  }

  void _alEditarCampos() {
    final modificados =
        _clienteController.text != _clienteInicial ||
        _telefonoController.text != (_telefonoInicial ?? '');
    if (modificados != _camposModificados) {
      setState(() => _camposModificados = modificados);
    }
  }

  @override
  void initState() {
    super.initState();
    // Retrasado es un estado derivado: se muestra vía estadoEfectivo y nunca
    // se persiste, igual que en el detalle de pedido.
    _manualidad = widget.manualidad;
    _fechaEntrega = _manualidad.fechaEntrega;
    _clienteController = TextEditingController(text: _manualidad.cliente);
    _telefonoController = TextEditingController(
      text: _manualidad.telefono ?? '',
    );
    _fechaController = TextEditingController(
      text: formatearFecha(_fechaEntrega),
    );
    _fechaInicial = _fechaEntrega;
    _estadoInicial = _manualidad.estado;
    _pagadoInicial = _manualidad.pagado == true;
    _anticipoInicial = _manualidad.anticipo;
    _clienteInicial = _clienteController.text;
    _telefonoInicial = _manualidad.telefono;
    _productosInicial = _manualidad.productos ?? [];
    _abonosInicial = _manualidad.abonos;
    _imagenes = [...(_manualidad.imagenes ?? [])];
    _imagenesInicial = [..._imagenes];
    _clienteController.addListener(_alEditarCampos);
    _telefonoController.addListener(_alEditarCampos);
  }

  @override
  void dispose() {
    _clienteController
      ..removeListener(_alEditarCampos)
      ..dispose();
    _telefonoController
      ..removeListener(_alEditarCampos)
      ..dispose();
    _fechaController.dispose();
    super.dispose();
  }

  Future<void> _seleccionarFecha() async {
    final fecha = await showDatePicker(
      context: context,
      initialDate: _fechaEntrega,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (fecha != null) {
      setState(() {
        _fechaEntrega = fecha;
        _fechaController.text = formatearFecha(fecha);
      });
    }
  }

  void _alternarPagado(bool valor) {
    setState(
      () => _manualidad = _manualidad.copyWith(
        pagado: valor,
        anticipo: valor ? null : _anticipoInicial,
      ),
    );
  }

  Future<void> _agregarProducto() async {
    final producto = await _abrirProducto();
    if (producto == null || !mounted) {
      return;
    }
    setState(
      () => _manualidad = _manualidad.copyWith(
        productos: List<ProductoManualidad>.from(_manualidad.productos ?? [])
          ..add(producto),
      ),
    );
  }

  Future<void> _editarProducto(int indice) async {
    final producto = await _abrirProducto(
      editar: _manualidad.productos?[indice],
    );
    if (producto == null || !mounted) {
      return;
    }
    final productos = List<ProductoManualidad>.from(_manualidad.productos ?? [])
      ..[indice] = producto;
    setState(() => _manualidad = _manualidad.copyWith(productos: productos));
  }

  Future<ProductoManualidad?> _abrirProducto({ProductoManualidad? editar}) {
    return Navigator.push<ProductoManualidad>(
      context,
      MaterialPageRoute(
        builder: (context) => ProductoManualidadScreen(
          producto: editar,
          costoObligatorio: _pagado,
        ),
      ),
    );
  }

  void _quitarProducto(int indice) {
    final productos = List<ProductoManualidad>.from(_manualidad.productos ?? [])
      ..removeAt(indice);
    setState(() => _manualidad = _manualidad.copyWith(productos: productos));
  }

  bool _validarFormulario() {
    final valido = _formKey.currentState?.validate() ?? false;
    final costoNegativo = _detalleCostoNegativo;
    final hayProductos = (_manualidad.productos ?? []).isNotEmpty;
    final costosOk = !_faltaCostoPagado && costoNegativo == null;
    if (valido && hayProductos && costosOk) {
      return true;
    }
    setState(() => _intentoGuardar = true);
    if (valido) {
      _desplazarAProductos();
    } else {
      _desplazarAlPrimerError();
    }
    if (!valido) {
      _mostrarAviso('Revisa los campos marcados antes de guardar');
    } else if (costoNegativo != null) {
      _mostrarAviso(costoNegativo);
    }
    return false;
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

  void _desplazarAProductos() {
    final contexto = _productosKey.currentContext;
    if (contexto == null) {
      return;
    }
    Scrollable.ensureVisible(
      contexto,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      alignment: 0.2,
    );
  }

  void _mostrarAviso(String mensaje) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(mensaje), backgroundColor: AppColors.alert),
      );
  }

  Future<void> _agregarAbono() async {
    final abono = await Navigator.push<Abono>(
      context,
      MaterialPageRoute(
        builder: (context) =>
            AbonoPedidoScreen(saldoDisponible: _manualidad.topeAbono),
      ),
    );
    if (abono == null || !mounted) {
      return;
    }
    final saldoActual = _manualidad.topeAbono;
    if (saldoActual != null && abono.monto > saldoActual) {
      _mostrarAviso(
        'El abono de ${formatearMonto(abono.monto)} supera el saldo '
        'pendiente de ${formatearMonto(saldoActual)}',
      );
      return;
    }
    final estadoAntes = _manualidad.estadoEfectivo;
    setState(
      () => _manualidad = _manualidad.copyWith(
        abonos: List<Abono>.from(_manualidad.abonos)..add(abono),
      ),
    );
    final monto = formatearMonto(abono.monto);
    final sePago =
        estadoAntes != EstadoManualidad.pagado &&
        _manualidad.estadoEfectivo == EstadoManualidad.pagado;
    _mostrarAvisoExito(
      sePago
          ? 'Abono de $monto registrado. El trabajo quedó pagado por completo.'
          : 'Abono de $monto registrado',
      color: sePago ? AppColors.primary : null,
    );
  }

  Future<void> _eliminarAbono(int indice) async {
    if (indice >= _manualidad.abonos.length) return;
    final abono = _manualidad.abonos[indice];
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
    final abonos = List<Abono>.from(_manualidad.abonos)..removeAt(indice);
    setState(() => _manualidad = _manualidad.copyWith(abonos: abonos));
    _mostrarAvisoExito('Abono de ${formatearMonto(abono.monto)} eliminado');
  }

  void _mostrarAvisoExito(String mensaje, {Color? color}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje), backgroundColor: color));
  }

  Future<void> _confirmarCambioEstado(EstadoManualidad nuevoEstado) async {
    final (titulo, desenlace, textoConfirmar) = switch (nuevoEstado) {
      EstadoManualidad.completado => (
        '¿Marcar como completado?',
        'completado',
        'Sí, completado',
      ),
      EstadoManualidad.entregado => (
        '¿Marcar como entregado?',
        'entregado',
        'Sí, entregado',
      ),
      _ => ('¿Cancelar este trabajo?', 'cancelado', 'Sí, cancelar'),
    };
    final esCancelacion = nuevoEstado == EstadoManualidad.cancelado;
    final confirmado = await confirmarAccion(
      context,
      titulo: titulo,
      mensaje: 'El trabajo de ${_manualidad.cliente} quedará como $desenlace.',
      textoConfirmar: textoConfirmar,
      icono: esCancelacion ? Icons.cancel_outlined : Icons.check_circle_outline,
      color: esCancelacion ? AppColors.alert : AppColors.primary,
    );
    if (!confirmado || !mounted) {
      return;
    }
    setState(
      () => _manualidad = _manualidad.copyWith(
        estado: nuevoEstado,
        // Solo las transiciones terminales sellan la fecha de cierre: es la
        // que después ordena y purga el historial. Completado es producción
        // terminada, el trabajo sigue abierto, y Pagado es derivado.
        fechaCierre: nuevoEstado == EstadoManualidad.completado
            ? _manualidad.fechaCierre
            : DateTime.now(),
      ),
    );
  }

  Future<void> _guardar() async {
    if (!_validarFormulario()) {
      return;
    }
    await popRoute(
      _manualidad.copyWith(
        cliente: _clienteController.text.trim(),
        telefono: _telefonoController.text.trim(),
        producto: Manualidad.resumenProductos(_manualidad.productos ?? []),
        fechaEntrega: _fechaEntrega,
        imagenes: List.unmodifiable(_imagenes),
        productos: List.unmodifiable(_manualidad.productos ?? []),
        abonos: List.unmodifiable(_manualidad.abonos),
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
            child: Center(child: _EstadoBadge(estado: _vista.estadoEfectivo)),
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
              _CabeceraCard(manualidad: _vista),
              const SizedBox(height: 16),
              _ResumenFinancieroCard(manualidad: _vista),
              const SizedBox(height: 16),
              _AbonosCard(
                manualidad: _manualidad,
                onAgregar: _puedeAgregarAbono ? _agregarAbono : null,
                onEliminar: _puedeEliminarAbono ? _eliminarAbono : null,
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
                controller: _fechaController,
                readOnly: true,
                onTap: _seleccionarFecha,
                decoration: _decoration(
                  'Fecha de entrega',
                  Icons.calendar_today_outlined,
                ),
              ),
              _bloqueProductos(),
              const SizedBox(height: 16),
              _switchPagado(),
              const SizedBox(height: 16),
              ControlImagenes(
                imagenes: _imagenes,
                onChanged: (imagenes) => setState(() => _imagenes = imagenes),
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
              if (!_manualidad.esCerrado) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () =>
                      _confirmarCambioEstado(EstadoManualidad.completado),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: const BorderSide(color: AppColors.primary),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  icon: const Icon(Icons.task_alt),
                  label: const Text('Marcar como completado'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () =>
                      _confirmarCambioEstado(EstadoManualidad.entregado),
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
                      _confirmarCambioEstado(EstadoManualidad.cancelado),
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

  Widget _bloqueProductos() {
    final productos = _manualidad.productos ?? [];
    return Padding(
      key: _productosKey,
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Productos del pedido',
            style: TextStyle(
              color: AppColors.text,
              fontWeight: FontWeight.w600,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          if (productos.isEmpty)
            _avisoSinProductos()
          else
            for (var indice = 0; indice < productos.length; indice++)
              _tarjetaProducto(productos[indice], indice),
          const SizedBox(height: 4),
          OutlinedButton.icon(
            onPressed: _agregarProducto,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: const Icon(Icons.add),
            label: const Text('Agregar producto'),
          ),
          const SizedBox(height: 8),
          _filaCostoTotal(),
        ],
      ),
    );
  }

  Widget _avisoSinProductos() {
    final sinProductos = _intentoGuardar;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: sinProductos
              ? AppColors.alert
              : AppColors.primary.withValues(alpha: 0.25),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 38),
        child: Center(
          child: Text(
            sinProductos ? 'Agrega al menos un producto al pedido' : 'Puedes agregar varios productos, cada uno con su costo y su nota.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: sinProductos
                  ? AppColors.alert
                  : AppColors.text.withValues(alpha: 0.7),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tarjetaProducto(ProductoManualidad producto, int indice) {
    return Card(
      key: ValueKey('producto-$indice-${producto.nombre}'),
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => _editarProducto(indice),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      producto.nombre,
                      style: const TextStyle(
                        color: AppColors.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (producto.nota.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        producto.nota,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.text.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  producto.costo == null
                      ? 'Sin costo'
                      : formatearMonto(producto.costo!),
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => _quitarProducto(indice),
                tooltip: 'Quitar producto',
                icon: const Icon(Icons.delete_outline, color: AppColors.alert),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filaCostoTotal() {
    final costoTotal = _costoTotal;
    final error = _errorCostoTotal;
    final hayError = error != null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: hayError
            ? AppColors.alert.withValues(alpha: 0.08)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.calculate_outlined,
            color: AppColors.primary,
            size: 20,
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Costo total',
              style: TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            hayError
                ? error
                : costoTotal == null
                ? 'Sin costo definido'
                : formatearMonto(costoTotal),
            style: TextStyle(
              color: hayError ? AppColors.alert : AppColors.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _switchPagado() {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: SwitchListTile(
        value: _pagado,
        onChanged: _alternarPagado,
        activeThumbColor: AppColors.primary,
        title: const Text(
          'Pagado',
          style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class _CabeceraCard extends StatelessWidget {
  const _CabeceraCard({required this.manualidad});

  final Manualidad manualidad;

  @override
  Widget build(BuildContext context) {
    final telefono = manualidad.telefono ?? '';
    final sinTelefono = telefono.trim().isEmpty;
    return Card(
      elevation: 0,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              manualidad.cliente,
              style: const TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              Manualidad.resumenProductos(manualidad.productos ?? []),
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
                  sinTelefono ? 'Sin teléfono' : telefono,
                  style: TextStyle(
                    color: sinTelefono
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
                  'Registrado por: ${manualidad.creadoPor}',
                  style: const TextStyle(color: AppColors.text),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ResumenFinancieroCard extends StatelessWidget {
  const _ResumenFinancieroCard({required this.manualidad});

  final Manualidad manualidad;

  @override
  Widget build(BuildContext context) {
    final costo = manualidad.costoCalculado;
    final saldo = manualidad.saldo;
    final etiquetaSaldo = switch (saldo) {
      null => null,
      final valor when valor < 0 => 'Saldo a favor del cliente',
      final valor when valor == 0 => 'Estado de cuenta',
      _ => 'Saldo pendiente',
    };
    final avisos = <_Aviso>[];
    if (saldo != null && saldo < 0) {
      avisos.add(
        const _Aviso(
          texto:
              'Hay más dinero pagado que el costo del pedido. Ajusta el costo, '
              'el anticipo o elimina abonos para cuadrarlo.',
        ),
      );
    }
    if (saldo == 0 && costo != null && !(manualidad.pagado ?? false)) {
      avisos.add(
        const _Aviso(
          texto: 'El trabajo está pagado por completo.',
          color: AppColors.primary,
          icono: Icons.check_circle_outline,
        ),
      );
    }
    if (saldo == null && manualidad.abonos.isNotEmpty) {
      avisos.add(
        const _Aviso(
          texto: 'El trabajo no tiene costo definido, los abonos solo se acumulan.',
        ),
      );
    }
    if (manualidad.pagado ?? false) {
      avisos.add(
        const _Aviso(
          texto: 'Marcaste este trabajo como pagado.',
          color: AppColors.primary,
          icono: Icons.check_circle_outline,
        ),
      );
    }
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
            if (costo == null) ...[
              const Text(
                'Sin costo definido',
                style: TextStyle(
                  color: AppColors.alert,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
            ] else
              _FilaResumen(etiqueta: 'Costo', valor: formatearMonto(costo)),
            _FilaResumen(
              etiqueta: 'Anticipo',
              valor: manualidad.anticipo == null
                  ? 'Sin anticipo'
                  : formatearMonto(manualidad.anticipo!),
            ),
            _FilaResumen(
              etiqueta: 'Total abonado',
              valor: formatearMonto(manualidad.totalAbonado),
            ),
            if (saldo != null)
              _FilaResumen(
                etiqueta: etiquetaSaldo!,
                valor: formatearMonto(saldo.abs()),
                destacado: true,
                color: saldo < 0 ? AppColors.alert : AppColors.primary,
              ),
            for (final aviso in avisos) ...[
              const SizedBox(height: 8),
              _AvisoResumen(
                texto: aviso.texto,
                color: aviso.color,
                icono: aviso.icono,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Aviso {
  const _Aviso({
    required this.texto,
    this.color = AppColors.alert,
    this.icono = Icons.warning_amber_rounded,
  });

  final String texto;
  final Color color;
  final IconData icono;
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
    required this.manualidad,
    required this.onAgregar,
    required this.onEliminar,
  });

  final Manualidad manualidad;
  final VoidCallback? onAgregar;
  final void Function(int indice)? onEliminar;

  @override
  Widget build(BuildContext context) {
    final abonos = manualidad.abonos.asMap().entries.toList()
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

  final EstadoManualidad estado;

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
