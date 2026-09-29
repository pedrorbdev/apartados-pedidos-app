import 'package:flutter/material.dart';
<<<<<<< HEAD
=======
import 'package:image_picker/image_picker.dart';
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48

import '../data/mock_manualidades.dart';
import '../data/usuario_demo.dart';
import '../models/manualidad.dart';
<<<<<<< HEAD
import '../models/producto_manualidad.dart';
import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart';
import '../widgets/control_imagenes.dart';
import '../widgets/validacion_pedido.dart';
import 'producto_manualidad_screen.dart';
=======
import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart';
import '../widgets/imagen_miniatura.dart';
import '../widgets/validacion_pedido.dart';
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48

class NuevoPedidoManualidadScreen extends StatefulWidget {
  const NuevoPedidoManualidadScreen({super.key});

  @override
  State<NuevoPedidoManualidadScreen> createState() =>
      _NuevoPedidoManualidadScreenState();
}

class _NuevoPedidoManualidadScreenState
    extends State<NuevoPedidoManualidadScreen>
    with ConfirmarSalida {
  final _formKey = GlobalKey<FormState>();
<<<<<<< HEAD
  final _anticipoKey = GlobalKey<FormFieldState<String>>();
  final _productosKey = GlobalKey();
  final _clienteController = TextEditingController();
  final _telefonoController = TextEditingController();
  final _anticipoController = TextEditingController();
  late final TextEditingController _fechaController;
  late DateTime _fechaInicial;
  late DateTime _fechaEntrega;
  List<String> _imagenes = <String>[];
  final _productos = <ProductoManualidad>[];
  bool _pagado = false;
  bool _conTexto = false;
  bool _intentoGuardar = false;

  double? get _costoTotal => Manualidad.totalProductos(_productos);

  bool get _faltaCostoPagado => _pagado && (_costoTotal ?? 0) <= 0;
=======
  final _costoKey = GlobalKey<FormFieldState<String>>();
  final _clienteController = TextEditingController();
  final _telefonoController = TextEditingController();
  final _productoController = TextEditingController();
  final _especificacionesController = TextEditingController();
  final _costoController = TextEditingController();
  late final TextEditingController _fechaController;
  late DateTime _fechaInicial;
  late DateTime _fechaEntrega;
  final _imagenes = <String>[];
  final _picker = ImagePicker();
  bool _pagado = false;
  bool _conTexto = false;
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48

  @override
  bool get hayCambios =>
      _conTexto ||
      _fechaEntrega != _fechaInicial ||
      _pagado ||
<<<<<<< HEAD
      _productos.isNotEmpty ||
=======
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
      _imagenes.isNotEmpty;

  List<TextEditingController> get _campos => [
    _clienteController,
    _telefonoController,
<<<<<<< HEAD
    _anticipoController,
=======
    _productoController,
    _especificacionesController,
    _costoController,
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
  ];

  bool get _tieneTexto =>
      _campos.any((controller) => controller.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    _fechaInicial = DateTime.now();
    _fechaEntrega = _fechaInicial;
    _fechaController = TextEditingController(
      text: formatearFecha(_fechaEntrega),
    );
    for (final controller in _campos) {
      controller.addListener(_alEscribir);
    }
<<<<<<< HEAD
=======
    _recuperarImagenesPerdidas();
  }

  Future<void> _recuperarImagenesPerdidas() async {
    try {
      final perdidas = await _picker.retrieveLostData();
      if (perdidas.isEmpty || !mounted) {
        return;
      }
      _agregarImagenes(perdidas.files ?? const []);
    } on UnimplementedError catch (error) {
      debugPrint(
        'retrieveLostData no está soportado en esta plataforma: $error',
      );
    } on Exception catch (error) {
      debugPrint('No se pudieron recuperar las imágenes: $error');
    }
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
  }

  void _alEscribir() {
    final conTexto = _tieneTexto;
    if (conTexto != _conTexto) {
      setState(() => _conTexto = conTexto);
    }
  }

<<<<<<< HEAD
  void _revalidarAnticipo() => _anticipoKey.currentState?.validate();

=======
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
  @override
  void dispose() {
    for (final controller in _campos) {
      controller
        ..removeListener(_alEscribir)
        ..dispose();
    }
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
    setState(() => _pagado = valor);
<<<<<<< HEAD
    _revalidarAnticipo();
  }

  Future<void> _agregarProducto() async {
    final producto = await _abrirProducto();
    if (producto == null || !mounted) {
      return;
    }
    setState(() => _productos.add(producto));
    _revalidarAnticipo();
  }

  Future<void> _editarProducto(int indice) async {
    final producto = await _abrirProducto(editar: _productos[indice]);
    if (producto == null || !mounted) {
      return;
    }
    setState(() => _productos[indice] = producto);
    _revalidarAnticipo();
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
    setState(() => _productos.removeAt(indice));
    _revalidarAnticipo();
  }

  String? _validarAnticipo(String? value) {
    return validarAnticipoSinSaldoNegativo(
      valorCosto: _costoTotal?.toString(),
      valorAnticipo: value,
      totalAbonado: 0,
    );
  }

  bool _validarFormulario() {
    final valido = _formKey.currentState?.validate() ?? false;
    final productosOk = _productos.isNotEmpty && !_faltaCostoPagado;
    if (valido && productosOk) {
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
=======
    _costoKey.currentState?.validate();
  }

  Future<void> _abrirOrigenImagenes() async {
    final origen = await showModalBottomSheet<_OrigenImagen>(
      context: context,
      showDragHandle: true,
      builder: (context) => const _HojaOrigenImagen(),
    );
    switch (origen) {
      case _OrigenImagen.galeria:
        await _elegirDeGaleria();
      case _OrigenImagen.camara:
        await _tomarFoto();
      case null:
        return;
    }
  }

  Future<void> _elegirDeGaleria() async {
    try {
      final archivos = await _picker.pickMultiImage(
        maxWidth: 1600,
        imageQuality: 85,
      );
      _agregarImagenes(archivos);
    } on Exception catch (error) {
      _avisar('No se pudieron abrir las imágenes: $error');
    }
  }

  Future<void> _tomarFoto() async {
    try {
      final archivo = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (archivo != null) {
        _agregarImagenes([archivo]);
      }
    } on Exception catch (error) {
      _avisar('No se pudo tomar la foto: $error');
    }
  }

  void _agregarImagenes(List<XFile> archivos) {
    if (archivos.isEmpty || !mounted) {
      return;
    }
    setState(() {
      for (final archivo in archivos) {
        final ruta = archivo.path;
        if (!_imagenes.contains(ruta)) {
          _imagenes.add(ruta);
        }
      }
    });
  }

  void _quitarImagen(String ruta) {
    setState(() => _imagenes.remove(ruta));
  }

  void _avisar(String mensaje) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(mensaje), backgroundColor: AppColors.alert),
      );
  }

  String? _validarCosto(String? value) {
    if (_pagado) {
      final costo = parseMonto(value);
      if (costo == null || costo == 0) {
        return 'Ingresa el costo del trabajo';
      }
    }
    return validarMontoOpcional(value);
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
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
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

<<<<<<< HEAD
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

=======
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
  Future<void> _guardar() async {
    if (!_validarFormulario()) {
      return;
    }
    final manualidad = Manualidad(
      id: 'm${(mockManualidades.length + 1).toString().padLeft(3, '0')}',
      cliente: _clienteController.text.trim(),
      telefono: _telefonoController.text.trim(),
<<<<<<< HEAD
      producto: Manualidad.resumenProductos(_productos),
=======
      producto: _productoController.text.trim(),
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
      fechaEntrega: _fechaEntrega,
      estado: EstadoManualidad.pendiente,
      creadoPor: usuarioDemo,
      createdAt: DateTime.now(),
<<<<<<< HEAD
      anticipo: _pagado ? null : parseMonto(_anticipoController.text),
      pagado: _pagado,
      imagenes: List.unmodifiable(_imagenes),
      productos: List.unmodifiable(_productos),
=======
      costo: parseMonto(_costoController.text),
      especificaciones: _especificacionesController.text.trim(),
      pagado: _pagado,
      imagenes: List.unmodifiable(_imagenes),
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
    );
    await popRoute(manualidad);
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
                textCapitalization: TextCapitalization.words,
<<<<<<< HEAD
                decoration: _decoration(
                  'Cliente',
                  Icons.person_outline,
                  helper: 'Nombre de quien hace el pedido',
                ),
=======
                decoration: _decoration('Cliente', Icons.person_outline),
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _telefonoController,
                validator: validarObligatorio,
                keyboardType: TextInputType.phone,
<<<<<<< HEAD
                decoration: _decoration(
                  'Teléfono',
                  Icons.phone_outlined,
                  helper: 'Número para avisar el avance',
                ),
=======
                decoration: _decoration('Teléfono', Icons.phone_outlined),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _productoController,
                validator: validarObligatorio,
                textCapitalization: TextCapitalization.sentences,
                decoration: _decoration('Producto', Icons.handyman_outlined),
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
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
<<<<<<< HEAD
              _bloqueProductos(),
              _bloqueAnticipo(),
              const SizedBox(height: 16),
              _switchPagado(),
              const SizedBox(height: 16),
              ControlImagenes(
                imagenes: _imagenes,
                onChanged: (imagenes) => setState(() => _imagenes = imagenes),
              ),
=======
              const SizedBox(height: 16),
              TextFormField(
                controller: _especificacionesController,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 4,
                decoration: _decoration(
                  'Especificaciones (opcional)',
                  Icons.notes_outlined,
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
                decoration: _decoration(
                  _pagado ? 'Costo' : 'Costo (opcional)',
                  Icons.attach_money,
                ),
              ),
              const SizedBox(height: 16),
              _switchPagado(),
              const SizedBox(height: 16),
              _controlImagenes(),
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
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

<<<<<<< HEAD
  Widget _bloqueProductos() {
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
    final faltaCosto = _intentoGuardar && _faltaCostoPagado;
    final texto = faltaCosto
        ? 'Ingresa el costo de al menos un producto'
        : costoTotal == null
        ? 'Sin costo definido'
        : formatearMonto(costoTotal);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: faltaCosto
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
            texto,
            style: TextStyle(
              color: faltaCosto ? AppColors.alert : AppColors.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _bloqueAnticipo() {
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: _pagado
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 16),
              child: TextFormField(
                key: _anticipoKey,
                controller: _anticipoController,
                validator: _validarAnticipo,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: _decoration(
                  'Anticipo (opcional)',
                  Icons.payments_outlined,
                  helper: 'Ej. 500',
                ),
              ),
            ),
    );
  }

=======
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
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
<<<<<<< HEAD
=======
        subtitle: const Text(
          'El trabajo ya está liquidado',
          style: TextStyle(color: AppColors.text),
        ),
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
      ),
    );
  }

<<<<<<< HEAD
  InputDecoration _decoration(String label, IconData icon, {String? helper}) {
    return InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 1,
=======
  Widget _controlImagenes() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          onPressed: _abrirOrigenImagenes,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: const Text('Agregar imágenes'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primary,
            side: const BorderSide(color: AppColors.primary),
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        if (_imagenes.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 72,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _imagenes.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final ruta = _imagenes[index];
                return ImagenMiniatura(
                  key: ValueKey(ruta),
                  ruta: ruta,
                  alQuitar: () => _quitarImagen(ruta),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  InputDecoration _decoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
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
<<<<<<< HEAD
=======

enum _OrigenImagen { galeria, camara }

class _HojaOrigenImagen extends StatelessWidget {
  const _HojaOrigenImagen();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(
              Icons.photo_library_outlined,
              color: AppColors.primary,
            ),
            title: const Text('Elegir de la galería'),
            onTap: () => Navigator.pop(context, _OrigenImagen.galeria),
          ),
          ListTile(
            leading: const Icon(
              Icons.photo_camera_outlined,
              color: AppColors.primary,
            ),
            title: const Text('Tomar foto'),
            onTap: () => Navigator.pop(context, _OrigenImagen.camara),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
>>>>>>> 50ff773cda8fbff9245ee1edaaec60c4c55c1b48
