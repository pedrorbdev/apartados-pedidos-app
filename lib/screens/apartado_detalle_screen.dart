import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/abono.dart';
import '../models/apartado.dart';
import '../models/producto_apartado.dart';
import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart';
import '../widgets/dialogo_confirmacion.dart';
import '../widgets/validacion_pedido.dart';
import 'abono_pedido_screen.dart';
import 'producto_apartado_screen.dart';

class ApartadoDetalleScreen extends StatefulWidget {
  const ApartadoDetalleScreen({super.key, required this.apartado});

  final Apartado apartado;

  @override
  State<ApartadoDetalleScreen> createState() => _ApartadoDetalleScreenState();
}

class _ApartadoDetalleScreenState extends State<ApartadoDetalleScreen>
    with ConfirmarSalida {
  final _formKey = GlobalKey<FormState>();
  final _productosKey = GlobalKey();
  late final TextEditingController _clienteController;
  late final TextEditingController _telefonoController;
  late final TextEditingController _vencimientoController;
  late Apartado _apartado;
  late DateTime _vencimiento;
  late DateTime _vencimientoInicial;
  late final String _clienteInicial;
  late final String _telefonoInicial;
  late final List<ProductoApartado> _productosInicial;
  late final List<Abono> _abonosInicial;
  bool _camposModificados = false;
  bool _intentoGuardar = false;
  late final bool _liquidadoAlAbrir;

  // null cuando el total cubre lo ya abonado; el mensaje se muestra en el
  // SnackBar y la barra de "Total del apartado" lleva una versión de una línea.
  String? get _detalleCostoNegativo => validarCostoSinSaldoNegativo(
    valorCosto: _apartado.total.toString(),
    valorAnticipo: null,
    totalAbonado: _apartado.totalAbonado,
  );

  String? get _errorTotal {
    if (!_intentoGuardar) {
      return null;
    }
    return _detalleCostoNegativo == null
        ? null
        : 'El costo no cubre lo ya pagado';
  }

  @override
  bool get hayCambios =>
      _camposModificados ||
      _vencimiento != _vencimientoInicial ||
      _productosDistintos ||
      !listEquals(_abonosInicial, _apartado.abonos);

  // El chip y los avisos leen de la copia en edición, no de _apartado: corregir
  // el vencimiento tiene que recalcular el estado en la misma pantalla, sin
  // esperar al guardado. El resto de la copia ya se va mutando con
  // setState, así que solo faltaba el vencimiento.
  Apartado get _vista => _apartado.copyWith(vencimiento: _vencimiento);

  // El sello se escribe una sola vez: el día en que el saldo pasa de un valor
  // pendiente a cero. Un apartado que ya venía liquidado al abrir conserva el
  // sello que tenía, o su ausencia, y no se re-data.
  DateTime? get _fechaCierreAlGuardar {
    final sello = _apartado.fechaCierre;
    if (sello != null) return sello;
    if (_liquidadoAlAbrir || !_apartado.esCerrado) return null;
    return DateTime.now();
  }

  bool get _productosDistintos {
    final productos = _apartado.productos;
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

  @override
  void initState() {
    super.initState();
    _apartado = widget.apartado;
    _liquidadoAlAbrir = _apartado.esCerrado;
    _vencimiento = _apartado.vencimiento;
    _vencimientoInicial = _vencimiento;
    _clienteController = TextEditingController(text: _apartado.cliente);
    _telefonoController = TextEditingController(text: _apartado.telefono);
    _vencimientoController = TextEditingController(
      text: formatearFecha(_vencimiento),
    );
    _clienteInicial = _clienteController.text;
    _telefonoInicial = _telefonoController.text;
    _productosInicial = _apartado.productos;
    _abonosInicial = _apartado.abonos;
    _clienteController.addListener(_alEditarCampos);
    _telefonoController.addListener(_alEditarCampos);
  }

  void _alEditarCampos() {
    final modificados =
        _clienteController.text != _clienteInicial ||
        _telefonoController.text != _telefonoInicial;
    if (modificados != _camposModificados) {
      setState(() => _camposModificados = modificados);
    }
  }

  @override
  void dispose() {
    _clienteController
      ..removeListener(_alEditarCampos)
      ..dispose();
    _telefonoController
      ..removeListener(_alEditarCampos)
      ..dispose();
    _vencimientoController.dispose();
    super.dispose();
  }

  // Un apartado no puede vencer antes de existir, así que el piso es la fecha
  // de creación. Si el registro fuera inconsistente —creación posterior al
  // vencimiento—, el piso cae al vencimiento porque showDatePicker lanza una
  // aserción cuando initialDate es anterior a firstDate.
  DateTime get _primeraFechaVencimiento {
    final creacion = _apartado.fechaCreacion;
    final piso = DateTime(creacion.year, creacion.month, creacion.day);
    return piso.isAfter(_apartado.vencimiento) ? _apartado.vencimiento : piso;
  }

  Future<void> _seleccionarVencimiento() async {
    final fecha = await showDatePicker(
      context: context,
      initialDate: _vencimiento,
      firstDate: _primeraFechaVencimiento,
      lastDate: DateTime(2030),
    );
    if (fecha != null) {
      setState(() {
        _vencimiento = fecha;
        _vencimientoController.text = formatearFecha(fecha);
      });
    }
  }

  Future<void> _agregarProducto() async {
    final producto = await _abrirProducto();
    if (producto == null || !mounted) {
      return;
    }
    setState(
      () => _apartado = _apartado.copyWith(
        productos: [..._apartado.productos, producto],
      ),
    );
  }

  Future<void> _editarProducto(int indice) async {
    final producto = await _abrirProducto(editar: _apartado.productos[indice]);
    if (producto == null || !mounted) {
      return;
    }
    final productos = [..._apartado.productos]..[indice] = producto;
    setState(() => _apartado = _apartado.copyWith(productos: productos));
  }

  Future<ProductoApartado?> _abrirProducto({ProductoApartado? editar}) {
    return Navigator.push<ProductoApartado>(
      context,
      MaterialPageRoute(
        builder: (context) => ProductoApartadoScreen(producto: editar),
      ),
    );
  }

  void _quitarProducto(int indice) {
    final productos = [..._apartado.productos]..removeAt(indice);
    setState(() => _apartado = _apartado.copyWith(productos: productos));
  }

  Future<void> _agregarAbono() async {
    final abono = await Navigator.push<Abono>(
      context,
      MaterialPageRoute(
        builder: (context) =>
            AbonoPedidoScreen(saldoDisponible: _apartado.saldo),
      ),
    );
    if (abono == null || !mounted) {
      return;
    }
    if (abono.monto > _apartado.saldo) {
      _mostrarAviso(
        'El abono de ${formatearMonto(abono.monto)} supera el saldo '
        'pendiente de ${formatearMonto(_apartado.saldo)}',
      );
      return;
    }
    setState(
      () =>
          _apartado = _apartado.copyWith(abonos: [..._apartado.abonos, abono]),
    );
    _mostrarAvisoExito('Abono de ${formatearMonto(abono.monto)} registrado');
  }

  Future<void> _eliminarAbono(int indice) async {
    final abono = _apartado.abonos[indice];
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
    final abonos = [..._apartado.abonos]..removeAt(indice);
    setState(() => _apartado = _apartado.copyWith(abonos: abonos));
    _mostrarAvisoExito('Abono de ${formatearMonto(abono.monto)} eliminado');
  }

  bool _validarFormulario() {
    final valido = _formKey.currentState?.validate() ?? false;
    final costoNegativo = _detalleCostoNegativo;
    final hayProductos = _apartado.productos.isNotEmpty;
    if (valido && hayProductos && costoNegativo == null) {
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

  void _mostrarAvisoExito(String mensaje) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

  Future<void> _guardar() async {
    if (!_validarFormulario()) {
      return;
    }
    await popRoute(
      _apartado.copyWith(
        cliente: _clienteController.text.trim(),
        telefono: _telefonoController.text.trim(),
        vencimiento: _vencimiento,
        productos: List.unmodifiable(_apartado.productos),
        abonos: List.unmodifiable(_apartado.abonos),
        fechaCierre: _fechaCierreAlGuardar,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalle del apartado'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(child: _EstadoBadge(estado: _vista.estado)),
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
              _CabeceraCard(apartado: _apartado),
              const SizedBox(height: 16),
              _ResumenFinancieroCard(apartado: _vista),
              const SizedBox(height: 16),
              _AbonosCard(
                apartado: _apartado,
                onAgregar: _apartado.saldo <= 0 ? null : _agregarAbono,
                onEliminar: _eliminarAbono,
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
                controller: _vencimientoController,
                readOnly: true,
                onTap: _seleccionarVencimiento,
                decoration: _decoration(
                  'Vencimiento',
                  Icons.calendar_today_outlined,
                  helper: 'Por defecto 2 meses desde la creación',
                ),
              ),
              _bloqueProductos(),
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
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _decoration(String label, IconData icon, {String? helper}) {
    return InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 1,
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
    final productos = _apartado.productos;
    return Padding(
      key: _productosKey,
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Productos del apartado',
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
          _filaTotal(),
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
            sinProductos ? 'Agrega al menos un producto al apartado' : 'Puedes agregar varios productos, cada uno con su costo y su nota.',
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

  Widget _tarjetaProducto(ProductoApartado producto, int indice) {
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
                  formatearMonto(producto.costo),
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

  Widget _filaTotal() {
    final error = _errorTotal;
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
              'Total del apartado',
              style: TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            hayError ? error : formatearMonto(_apartado.total),
            style: TextStyle(
              color: hayError ? AppColors.alert : AppColors.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _CabeceraCard extends StatelessWidget {
  const _CabeceraCard({required this.apartado});

  final Apartado apartado;

  @override
  Widget build(BuildContext context) {
    final sinTelefono = apartado.telefono.trim().isEmpty;
    return Card(
      elevation: 0,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              apartado.cliente,
              style: const TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              apartado.resumenProductos,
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
                  sinTelefono ? 'Sin teléfono' : apartado.telefono,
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
                  'Registrado por: ${apartado.creadoPor}',
                  style: const TextStyle(color: AppColors.text),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${apartado.id} · Creado el ${formatearFecha(apartado.fechaCreacion)}',
              style: TextStyle(
                color: AppColors.text.withValues(alpha: 0.6),
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResumenFinancieroCard extends StatelessWidget {
  const _ResumenFinancieroCard({required this.apartado});

  final Apartado apartado;

  @override
  Widget build(BuildContext context) {
    final saldo = apartado.saldo;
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
            _FilaResumen(
              etiqueta: 'Total',
              valor: formatearMonto(apartado.total),
            ),
            _FilaResumen(
              etiqueta: 'Total abonado',
              valor: formatearMonto(apartado.totalAbonado),
            ),
            _FilaResumen(
              etiqueta: saldo == 0 ? 'Estado de cuenta' : 'Saldo pendiente',
              valor: formatearMonto(saldo),
              destacado: true,
              color: AppColors.primary,
            ),
            if (apartado.estado == ApartadoEstado.liquidado) ...[
              const SizedBox(height: 8),
              const _AvisoResumen(
                texto: 'El apartado está liquidado.',
                color: AppColors.primary,
                icono: Icons.check_circle_outline,
              ),
            ],
            if (apartado.estado == ApartadoEstado.retrasado) ...[
              const SizedBox(height: 8),
              _AvisoResumen(
                texto:
                    'Venció el ${formatearFecha(apartado.vencimiento)} y todavía '
                    'tiene saldo pendiente.',
                color: AppColors.alert,
                icono: Icons.warning_amber_rounded,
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
    required this.apartado,
    required this.onAgregar,
    required this.onEliminar,
  });

  final Apartado apartado;
  final VoidCallback? onAgregar;
  final void Function(int indice)? onEliminar;

  @override
  Widget build(BuildContext context) {
    final abonos = apartado.abonos.asMap().entries.toList()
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
              for (final abono in abonos)
                _FilaAbono(
                  abono: abono.value,
                  onEliminar: () => onEliminar!(abono.key),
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

  final ApartadoEstado estado;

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
