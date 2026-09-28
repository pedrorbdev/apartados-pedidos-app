import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/mock_manualidades.dart';
import '../data/usuario_demo.dart';
import '../models/manualidad.dart';
import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart';
import '../widgets/imagen_miniatura.dart';
import '../widgets/validacion_pedido.dart';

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

  @override
  bool get hayCambios =>
      _conTexto ||
      _fechaEntrega != _fechaInicial ||
      _pagado ||
      _imagenes.isNotEmpty;

  List<TextEditingController> get _campos => [
    _clienteController,
    _telefonoController,
    _productoController,
    _especificacionesController,
    _costoController,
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
  }

  void _alEscribir() {
    final conTexto = _tieneTexto;
    if (conTexto != _conTexto) {
      setState(() => _conTexto = conTexto);
    }
  }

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
    final manualidad = Manualidad(
      id: 'm${(mockManualidades.length + 1).toString().padLeft(3, '0')}',
      cliente: _clienteController.text.trim(),
      telefono: _telefonoController.text.trim(),
      producto: _productoController.text.trim(),
      fechaEntrega: _fechaEntrega,
      estado: EstadoManualidad.pendiente,
      creadoPor: usuarioDemo,
      createdAt: DateTime.now(),
      costo: parseMonto(_costoController.text),
      especificaciones: _especificacionesController.text.trim(),
      pagado: _pagado,
      imagenes: List.unmodifiable(_imagenes),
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
                decoration: _decoration('Producto', Icons.handyman_outlined),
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
        subtitle: const Text(
          'El trabajo ya está liquidado',
          style: TextStyle(color: AppColors.text),
        ),
      ),
    );
  }

  Widget _controlImagenes() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _zonaImagenes(),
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

  Widget _zonaImagenes() {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: _abrirOrigenImagenes,
        borderRadius: BorderRadius.circular(12),
        child: CustomPaint(
          foregroundPainter: _BordePunteadoPainter(
            color: AppColors.primary.withValues(alpha: 0.45),
            radio: 12,
          ),
          child: _imagenes.isEmpty ? _zonaVacia() : _zonaConImagenes(),
        ),
      ),
    );
  }

  Widget _zonaVacia() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.add_photo_alternate_outlined,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Agregar imágenes',
            style: TextStyle(
              color: AppColors.text,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Desde la galería o la cámara',
            style: TextStyle(
              fontSize: 12,
              color: AppColors.text.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }

  Widget _zonaConImagenes() {
    final total = _imagenes.length;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      child: Row(
        children: [
          const Icon(
            Icons.add_photo_alternate_outlined,
            color: AppColors.primary,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$total ${total == 1 ? 'imagen' : 'imágenes'} · Agregar más',
              style: const TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.primary),
        ],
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

enum _OrigenImagen { galeria, camara }

class _BordePunteadoPainter extends CustomPainter {
  const _BordePunteadoPainter({required this.color, required this.radio});

  final Color color;
  final double radio;

  static const _trazo = 6.0;
  static const _separacion = 5.0;

  @override
  void paint(Canvas canvas, Size size) {
    final pintura = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    final contorno = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radio)),
      );
    for (final metrica in contorno.computeMetrics()) {
      var inicio = 0.0;
      while (inicio < metrica.length) {
        final fin = math.min(inicio + _trazo, metrica.length);
        canvas.drawPath(metrica.extractPath(inicio, fin), pintura);
        inicio = fin + _separacion;
      }
    }
  }

  @override
  bool shouldRepaint(_BordePunteadoPainter anterior) =>
      anterior.color != color || anterior.radio != radio;
}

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
