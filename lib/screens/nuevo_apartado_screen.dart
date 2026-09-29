import 'package:flutter/material.dart';

import '../data/mock_apartados.dart';
import '../data/usuario_demo.dart';
import '../models/abono.dart';
import '../models/apartado.dart';
import '../models/producto_apartado.dart';
import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart';
import '../widgets/validacion_pedido.dart';
import 'producto_apartado_screen.dart';

class NuevoApartadoScreen extends StatefulWidget {
  const NuevoApartadoScreen({super.key});

  @override
  State<NuevoApartadoScreen> createState() => _NuevoApartadoScreenState();
}

class _NuevoApartadoScreenState extends State<NuevoApartadoScreen>
    with ConfirmarSalida {
  final _formKey = GlobalKey<FormState>();
  final _abonoKey = GlobalKey<FormFieldState<String>>();
  final _productosKey = GlobalKey();
  final _clienteController = TextEditingController();
  final _telefonoController = TextEditingController();
  final _abonoController = TextEditingController();
  late final TextEditingController _vencimientoController;
  late DateTime _vencimientoInicial;
  late DateTime _vencimiento;
  final _productos = <ProductoApartado>[];
  bool _conTexto = false;
  bool _intentoGuardar = false;

  // El costo del producto es obligatorio, así que el total nunca es nulo.
  double get _costoTotal {
    final suma = _productos.fold<double>(0, (acc, p) => acc + p.costo);
    return Apartado.redondearMonto(suma);
  }

  @override
  bool get hayCambios =>
      _conTexto || _vencimiento != _vencimientoInicial || _productos.isNotEmpty;

  List<TextEditingController> get _campos => [
    _clienteController,
    _telefonoController,
    _abonoController,
  ];

  bool get _tieneTexto =>
      _campos.any((controller) => controller.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    final hoy = DateTime.now();
    _vencimientoInicial = Apartado.vencimientoPorDefecto(hoy);
    _vencimiento = _vencimientoInicial;
    _vencimientoController = TextEditingController(
      text: formatearFecha(_vencimiento),
    );
    for (final controller in _campos) {
      controller.addListener(_alEscribir);
    }
  }

  void _alEscribir() {
    final conTexto = _tieneTexto;
    if (conTexto != _conTexto) {
      setState(() => _conTexto = conTexto);
    }
  }

  void _revalidarAbono() => _abonoKey.currentState?.validate();

  @override
  void dispose() {
    for (final controller in _campos) {
      controller
        ..removeListener(_alEscribir)
        ..dispose();
    }
    _vencimientoController.dispose();
    super.dispose();
  }

  Future<void> _seleccionarVencimiento() async {
    final hoy = DateTime.now();
    final fecha = await showDatePicker(
      context: context,
      initialDate: _vencimiento,
      firstDate: DateTime(hoy.year, hoy.month, hoy.day),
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
    setState(() => _productos.add(producto));
    _revalidarAbono();
  }

  Future<void> _editarProducto(int indice) async {
    final producto = await _abrirProducto(editar: _productos[indice]);
    if (producto == null || !mounted) {
      return;
    }
    setState(() => _productos[indice] = producto);
    _revalidarAbono();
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
    setState(() => _productos.removeAt(indice));
    _revalidarAbono();
  }

  String? _validarAbono(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }
    if (_productos.isEmpty) {
      return 'Agrega un producto con su costo antes de capturar el abono';
    }
    return validarAbonoContrahSaldo(
      valorMonto: value,
      saldoDisponible: _costoTotal,
    );
  }

  bool _validarFormulario() {
    final valido = _formKey.currentState?.validate() ?? false;
    if (valido && _productos.isNotEmpty) {
      return true;
    }
    setState(() => _intentoGuardar = true);
    if (valido) {
      _desplazarAProductos();
    } else {
      _desplazarAlPrimerError();
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Revisa los campos marcados antes de guardar'),
          backgroundColor: AppColors.alert,
        ),
      );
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

  Future<void> _guardar() async {
    if (!_validarFormulario()) {
      return;
    }
    final monto = parseMonto(_abonoController.text);
    final apartado = Apartado(
      id: 'A-${(mockApartados.length + 1).toString().padLeft(3, '0')}',
      cliente: _clienteController.text.trim(),
      creadoPor: usuarioDemo,
      fechaCreacion: DateTime.now(),
      vencimiento: _vencimiento,
      telefono: _telefonoController.text.trim(),
      productos: List.unmodifiable(_productos),
      abonos: List.unmodifiable([
        if (monto != null) Abono(fecha: DateTime.now(), monto: monto),
      ]),
    );
    await popRoute(apartado);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo Apartado')),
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
                textCapitalization: TextCapitalization.words,
                decoration: _decoration(
                  'Cliente',
                  Icons.person_outline,
                  helper: 'Nombre de quien aparta',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _telefonoController,
                validator: validarObligatorio,
                keyboardType: TextInputType.phone,
                decoration: _decoration(
                  'Teléfono',
                  Icons.phone_outlined,
                  helper: 'Número para avisar el avance',
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _vencimientoController,
                readOnly: true,
                onTap: _seleccionarVencimiento,
                decoration: _decoration(
                  'Vencimiento',
                  Icons.calendar_today_outlined,
                  helper: 'Por defecto 2 meses desde hoy',
                ),
              ),
              _bloqueProductos(),
              const SizedBox(height: 16),
              TextFormField(
                key: _abonoKey,
                controller: _abonoController,
                validator: _validarAbono,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: _decoration(
                  'Abono inicial (opcional)',
                  Icons.payments_outlined,
                  helper: 'Ej. 500',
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

  Widget _bloqueProductos() {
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
          if (_productos.isEmpty)
            _avisoSinProductos()
          else
            for (var indice = 0; indice < _productos.length; indice++)
              _tarjetaProducto(_productos[indice], indice),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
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
            formatearMonto(_costoTotal),
            style: const TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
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
}
