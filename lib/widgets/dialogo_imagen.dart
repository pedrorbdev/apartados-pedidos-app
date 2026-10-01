import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'imagen_completa.dart';

/// Abre la imagen de referencia a pantalla completa, con zoom.
///
/// El fondo es el pizarra oscuro de la paleta y no `surface`: es la única
/// excepción a "el blanco es el fondo y nada más", porque una foto necesita un
/// fondo que la destaque.
///
/// Para cambiar de imagen se toca su miniatura en la tira de abajo y no se
/// desliza: el `PageView` y el `InteractiveViewer` se pelean el mismo arrastre
/// horizontal —el visor acepta cualquier gesto que pase el *slop* con tal de
/// pillar el pellizco, porque su reconocedor no mira si el paneo está
/// habilitado— y con las dos montadas la que gana siempre es el visor.
Future<void> mostrarImagen(
  BuildContext context, {
  required List<String> imagenes,
  required int indice,
}) {
  if (imagenes.isEmpty) {
    return Future<void>.value();
  }
  return showDialog<void>(
    context: context,
    useSafeArea: true,
    builder: (context) => _VisorImagen(
      imagenes: imagenes,
      indiceInicial: indice.clamp(0, imagenes.length - 1),
    ),
  );
}

class _VisorImagen extends StatefulWidget {
  const _VisorImagen({required this.imagenes, required this.indiceInicial});

  final List<String> imagenes;
  final int indiceInicial;

  @override
  State<_VisorImagen> createState() => _VisorImagenState();
}

class _VisorImagenState extends State<_VisorImagen> {
  late int _indice = widget.indiceInicial;

  @override
  Widget build(BuildContext context) {
    // El diálogo ocupa toda la pantalla, así que la barrera queda debajo y no
    // hay "tocar afuera": se cierra con la X o con el botón de atrás.
    return Dialog.fullscreen(
      backgroundColor: AppColors.text,
      child: Column(
        children: [
          _barra(),
          // La clave da un visor nuevo por imagen: el zoom de la anterior no se
          // hereda y no hace falta resetear el controlador a mano (el visor se
          // reconstruye a sí mismo con cada cambio de la matriz, y resetearlo
          // durante el build está prohibido).
          Expanded(
            child: _PaginaImagen(
              key: ValueKey(widget.imagenes[_indice]),
              ruta: widget.imagenes[_indice],
            ),
          ),
          _tira(),
        ],
      ),
    );
  }

  Widget _barra() {
    return Row(
      children: [
        IconButton(
          onPressed: () => Navigator.pop(context),
          tooltip: 'Cerrar',
          icon: const Icon(Icons.close, color: Colors.white),
        ),
        Expanded(
          child: Text(
            'Imagen ${_indice + 1} de ${widget.imagenes.length}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        // Compensa el ancho del botón para que el contador quede centrado.
        const SizedBox(width: 48),
      ],
    );
  }

  Widget _tira() {
    if (widget.imagenes.length < 2) {
      return const SizedBox.shrink();
    }
    return SizedBox(
      height: 88,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        itemCount: widget.imagenes.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final elegida = index == _indice;
          return Semantics(
            button: true,
            selected: elegida,
            label: 'Ver imagen ${index + 1}',
            child: GestureDetector(
              onTap: () => setState(() => _indice = index),
              child: Container(
                width: 60,
                height: 64,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: elegida ? Colors.white : Colors.white24,
                    width: 2,
                  ),
                ),
                child: ImagenCompleta(ruta: widget.imagenes[index]),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PaginaImagen extends StatefulWidget {
  const _PaginaImagen({super.key, required this.ruta});

  final String ruta;

  @override
  State<_PaginaImagen> createState() => _PaginaImagenState();
}

class _PaginaImagenState extends State<_PaginaImagen> {
  static const _escalaDobleToque = 2.5;

  final _zoom = TransformationController();
  Offset? _toque;

  /// El controlador es la verdad del zoom: el pellizco y el doble toque
  /// escriben en él y no hay un estado paralelo que pueda desincronizarse.
  bool get _ampliada => _zoom.value.getMaxScaleOnAxis() > 1.01;

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  void _apuntarToque(TapDownDetails detalles) {
    _toque = detalles.localPosition;
  }

  void _doblarToque() {
    if (_ampliada) {
      _zoom.value = Matrix4.identity();
      return;
    }
    // El punto tocado se mantiene bajo el dedo: se translate lo que haga falta
    // para que el punto de la imagen que estaba ahí siga ahí tras escalar.
    final toque = _toque ?? _centro();
    final escena = _zoom.toScene(toque);
    _zoom.value = Matrix4.identity()
      ..translateByDouble(
        toque.dx - escena.dx * _escalaDobleToque,
        toque.dy - escena.dy * _escalaDobleToque,
        0,
        1,
      )
      ..scaleByDouble(
        _escalaDobleToque,
        _escalaDobleToque,
        _escalaDobleToque,
        1,
      );
  }

  Offset _centro() {
    final size = context.size;
    return size == null ? Offset.zero : Offset(size.width / 2, size.height / 2);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: _apuntarToque,
      onDoubleTap: _doblarToque,
      behavior: HitTestBehavior.opaque,
      child: InteractiveViewer(
        transformationController: _zoom,
        minScale: 1,
        maxScale: 5,
        // `SizedBox.expand` porque una imagen sin ancho ni alto se queda en su
        // tamaño intrínseco (los píxeles de la foto), que en un visor es o
        // minúsculo o más grande que la pantalla. Llena el hueco y deja que
        // `BoxFit.contain` la recorte; además deja la escala en 1 exacto al
        // abrir, que es lo que hace que "ampliada" signifique algo.
        child: SizedBox.expand(child: ImagenCompleta(ruta: widget.ruta)),
      ),
    );
  }
}
