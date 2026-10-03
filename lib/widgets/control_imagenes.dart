import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../theme/app_colors.dart';
import 'dialogo_imagen.dart';
import 'imagen_miniatura.dart';

class ControlImagenes extends StatefulWidget {
  const ControlImagenes({
    super.key,
    required this.imagenes,
    required this.onChanged,
  });

  final List<String> imagenes;
  final ValueChanged<List<String>> onChanged;

  @override
  State<ControlImagenes> createState() => _ControlImagenesState();
}

class _ControlImagenesState extends State<ControlImagenes> {
  final _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _recuperarImagenesPerdidas());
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

  Future<void> _abrirOrigenImagenes() async {
    final origen = await showModalBottomSheet<_OrigenImagen>(
      context: context,
      showDragHandle: true,
      builder: (context) => const _HojaOrigenImagen(),
    );
    if (!mounted) {
      return;
    }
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
    final imagenes = List<String>.from(widget.imagenes);
    for (final archivo in archivos) {
      final ruta = archivo.path;
      if (!imagenes.contains(ruta)) {
        imagenes.add(ruta);
      }
    }
    widget.onChanged(imagenes);
  }

  void _quitarImagen(String ruta) {
    final imagenes = List<String>.from(widget.imagenes)..remove(ruta);
    widget.onChanged(imagenes);
  }

  void _ampliarImagen(int indice) {
    mostrarImagen(
      context,
      // Copia: el visor se lee mientras la tira sigue viva.
      imagenes: List<String>.unmodifiable(widget.imagenes),
      indice: indice,
    );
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

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _zonaImagenes(),
        if (widget.imagenes.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 72,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: widget.imagenes.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final ruta = widget.imagenes[index];
                // El `Tooltip` envuelve al `GestureDetector` y no al revés: así
                // el "Ver en grande" se lee en la miniatura entera y no solo en
                // la parte que la `X` de quitar, dibujada encima en el `Stack`,
                // deja libre.
                return Tooltip(
                  message: 'Ver en grande',
                  child: Semantics(
                    button: true,
                    label: 'Ampliar imagen ${index + 1} de ${widget.imagenes.length}',
                    child: GestureDetector(
                      onTap: () => _ampliarImagen(index),
                      child: ImagenMiniatura(
                        key: ValueKey(ruta),
                        ruta: ruta,
                        alQuitar: () => _quitarImagen(ruta),
                      ),
                    ),
                  ),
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
          child: widget.imagenes.isEmpty ? _zonaVacia() : _zonaConImagenes(),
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
              color: AppColors.superficieSuave,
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
    final total = widget.imagenes.length;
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
